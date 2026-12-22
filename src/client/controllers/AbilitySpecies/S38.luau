--!nonstrict
-- S38 Chimecrest species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-s38-1201).
--
-- Kit: Shared.Pets.AbilityKits.S38 (roster-2 "S38 Chimecrest": living calligraphy, Tier 3, Standard, vermilion on ink
-- black). Template: S50 Sevenbell / S35 Luckdial (atlas body). This module draws what is specific to the species on top of
-- the Cast Director's shared spectacle stack: the brush strokes (solid ink-black slabs with a vermilion edge, built here
-- from parts), the hanging-stroke registry (Hook "Brushwork": every planted Stroke object hangs as part of its stroke for
-- 4 s and bursts when Q's seal detonates it), the cast props (the avatar's calligraphy brush, E's bronze bell, Q's seal and
-- paper world), the pooled hero meshes (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes
-- plus the species bakes in Shared.Vfx.S38ChimecrestNiagara, library "Chimecrest") and the crane's cast performance on its
-- AtlasPetRig body. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); S38 only puts a brush in
-- the casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S38" (plus Mark CastVerbs whose ground objects belong to S38 strokes). It
-- listens to EchowingNet.CastFX itself; the Cast Director loads it from controllers/AbilitySpecies.
--
-- Clocks: every cast layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast. Hanging strokes outlive their cast
-- and run on the Director's frozen-aware server clock (Clock of an unknown id), so a gate hold freezes them too.
-- Ownership in motion: the brush tip is the pet's CastOrigin (the beak) or the avatar brush's tip, read every frame;
-- strokes are painted from it with an ink thread and then hang where the server planted them (world space); E's bell, the
-- banners, R's arcs and Q's seal are planted on the server's footprint parts.
-- Law 11: every species part and pooled mesh fades through GroundReaction.WarningFactor each frame, per part.
--
-- Performance channels (batch 3 rule): every pose is keyed by anatomical channel through CHANNELS below, mapped to the atlas
-- crane's articulation groups. A rebuilt rig is a map edit (and, for a skinned rig, a per-bone applier).
--
-- Studio entry: S38.Debug(), S38.LayerLog(), S38.WaitFreeze(), S38.Ink(), S38.Bench() through the S38StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local S38 = {}

local KIT_ID = "S38"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad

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
-- Soft-hero retrofit G03 (claude-retrofit-g03-1209, 9 Dec): the bell is the kit Bell, the Q page, panels, mountains
-- and seal blocks carry the F4 Paper texture, the flying ink drops are Soft.Glob blobs and the F cut line is Neon
-- BeamCylinders. The strokes, their geysers and the avatar brush are unchanged (needs lead: no proven class).
local Soft = optional(controllers, "AbilitySoftVolume")
local PAPER_TEX = "rbxassetid://121418545718476" -- F4 chunk B Paper (6 studs per tile)
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (S38ChimecrestNiagara), registered as AbilityLibrary.Chimecrest
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S38ChimecrestNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Chimecrest = lib.Chimecrest or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 248, 234) -- kit core: warm paper white-hot
local VERMILION = Color3.fromRGB(226, 58, 30) -- kit saturated: cinnabar vermilion
local VERMILION_HOT = Color3.fromRGB(255, 132, 88)
local SEAL_RED = Color3.fromRGB(190, 38, 24) -- the seal block's body (vermilion in shade)
local INK = Color3.fromRGB(26, 18, 22) -- kit dark: warm ink black (the strokes, the ink smoke)
local INK_WASH = Color3.fromRGB(58, 50, 56) -- diluted ink for the mountains and floor wash
local PAPER = Color3.fromRGB(232, 222, 200) -- kit complement: parchment (Q's paper world)
local PAPER_SHADE = Color3.fromRGB(214, 202, 178)
local BRONZE = Color3.fromRGB(214, 160, 70) -- Tier 3 third hue: chime bronze
local BRONZE_LIGHT = Color3.fromRGB(255, 220, 150)
local TINT = { emissive = VERMILION, core = CORE, dark = INK }
local BRONZETINT = { emissive = BRONZE, core = CORE, dark = INK }
local PAPERTINT = { emissive = PAPER, core = CORE, dark = INK }

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, plants = 0, detonations = 0, generic = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S38/audio-cues.md lists the cues) ───────────────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S38.SetAudioHook(fn)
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

-- Hanging strokes outlive their cast: the Director's clock for an unknown id is its frozen-aware server time.
local function inkNow()
	return clockOf("S38ink")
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
	return clamp01(x) ^ (p or 2.5)
end

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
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

-- ── Per-layer stage log (acceptance step 3): first visible, peak and last visible, cast-clock seconds after windupAt.
local layerLogs = {}
local layerOrder = {}
local function stamp(st, name, amount)
	if not st or not st.t or not amount or amount <= 0 then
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

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts, poolId)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 12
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

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local LIB = "Chimecrest" -- species Niagara library (S38ChimecrestNiagara, registered at module start)

local function burst(st, library, effect, opts, poolId)
	if not Flip then
		return nil
	end
	opts.castId = poolId or (st and st.castId) or "S38ink"
	opts.quality = (st and st.quality) or opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	if opts.loopFor and not opts.lifetime then
		opts.lifetime = opts.loopFor
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	if not ok then
		noteError(h)
		return nil
	end
	if h and st then
		table.insert(st.flips, h)
	end
	return h
end

local function speciesBurst(st, effect, opts, poolId)
	if not Species or not Species[effect] then
		return nil
	end
	return burst(st, LIB, effect, opts, poolId)
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Instance.new("Folder")
		propFolder.Name = "S38Props"
		propFolder.Parent = Workspace
	end
	return propFolder
end

local inkFolder
local function inkParent()
	if not inkFolder or not inkFolder.Parent then
		inkFolder = Instance.new("Folder")
		inkFolder.Name = "S38Ink"
		inkFolder.Parent = Workspace
	end
	return inkFolder
end

local function newPart(name, shape, color, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.Transparency = 1
	p.Size = Vector3.one
	p.CFrame = CFrame.new(0, -4096, 0)
	p.Parent = parent
	return p
end

-- The F4 Paper texture on a solid block's faces, tinted (the opaque image hides Part.Color). Clears the plain gate.
local function paperFaces(p, colour, faces)
	if not p or p:FindFirstChild("S38Paper") then
		return
	end
	for _, face in faces or { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right, Enum.NormalId.Top } do
		local tx = Instance.new("Texture")
		tx.Name = "S38Paper"
		tx.Texture = PAPER_TEX
		tx.Face = face
		tx.StudsPerTileU, tx.StudsPerTileV = 6, 6
		tx.Color3 = colour or p.Color
		tx.Transparency = p.Transparency
		tx.Parent = p
	end
	-- a Texture still draws on a part at Transparency 1: it follows the part's fades
	p:GetPropertyChangedSignal("Transparency"):Connect(function()
		for _, tx in p:GetChildren() do
			if tx.Name == "S38Paper" then
				-- faster than the part: a translucent part's front and back textures stack and read nearly opaque
				tx.Transparency = 1 - (1 - p.Transparency) ^ 2
			end
		end
	end)
end

-- A Neon kit BeamCylinder from a to b (axis Y, pivot at its base), or nil when the pool refuses.
local function placeBeam(h, a, b, width, transparency)
	local d = b - a
	local len = d.Magnitude
	if len < 1e-3 then
		hide(h)
		return
	end
	h:SetSize(Vector3.new(width, len, width))
	h:PivotTo(CFrame.lookAt(a, b) * CFrame.Angles(-math.pi / 2, 0, 0))
	h:SetTransparency(transparency)
end

-- ── Kit stand-ins (legacy-29 phase 2, claude-legacy29-p2b-1211) ─────────────────────────────────────
-- A table that answers Size, CFrame, Position, Transparency, Color, Parent and Destroy like a Part and draws its box as
-- a pooled kit mesh or a Beam: pane = GlassPane on the box's XY face (thin on Z, pivot at its bottom edge); bar =
-- BeamCylinder along the box's longest axis (or opts.axis), a third wider (it draws about 1/1.33 of its box); orb =
-- SphereShell at the smallest axis (as a Ball draws); flat = a Beam in the box's XY plane (length X, width Y); ribbon = a
-- camera-facing Beam along the longest axis (or opts.axis). A refused mesh falls back to opts.fallback ("flat" or
-- "ribbon"), or returns nil so the caller keeps its Part. `_h.Part` is the drawn mesh (law 11 probes test it).
local KitStand = {}
local KIT_MESH = { pane = "GlassPane", bar = "BeamCylinder", orb = "SphereShell" }
local KIT_ENERGY = { [Enum.Material.Neon] = true, [Enum.Material.Glass] = true, [Enum.Material.ForceField] = true }
local KIT_PARK = CFrame.new(0, -4096, 0)

local function kitLong(size, axis)
	if axis == "X" or (axis == nil and size.X >= size.Y and size.X >= size.Z) then
		return size.X, size.Y, size.Z, CFrame.Angles(0, 0, -math.pi / 2), Vector3.xAxis
	elseif axis == "Z" or (axis == nil and size.Z >= size.Y) then
		return size.Z, size.X, size.Y, CFrame.Angles(math.pi / 2, 0, 0), Vector3.zAxis
	end
	return size.Y, size.X, size.Z, CFrame.identity, Vector3.yAxis
end

local function kitDraw(s)
	local size, cf = s._size, s._cf
	local h = s._h
	if h then
		if h.released then
			return
		end
		if s.kind == "pane" then
			h:SetSize(size)
			h:PivotTo(cf * CFrame.new(0, -size.Y * 0.5, 0))
		elseif s.kind == "bar" then
			local len, w1, w2, rot = kitLong(size, s.axis)
			h:SetSize(Vector3.new(math.max(0.05, w1 * 1.33), math.max(0.05, len), math.max(0.05, w2 * 1.33)))
			h:PivotTo(cf * rot * CFrame.new(0, -len * 0.5, 0))
		else
			local d = math.max(0.05, math.min(size.X, size.Y, size.Z))
			h:SetSize(Vector3.new(d, d, d))
			h:PivotTo(cf)
		end
		return
	end
	local b = s._beam
	if not b then
		return
	end
	local len, axisLocal, w
	if s.kind == "flat" then
		len, axisLocal, w = size.X, Vector3.xAxis, size.Y
	else
		local l, w1, w2, _, ax = kitLong(size, s.axis)
		len, axisLocal, w = l, ax, math.max(w1, w2)
	end
	local half = cf:VectorToWorldSpace(axisLocal) * (len * 0.5)
	local p0, p1 = cf.Position - half, cf.Position + half
	if s.kind == "flat" then
		s._a0.WorldCFrame = CFrame.fromMatrix(p0, cf.ZVector, cf.YVector)
		s._a1.WorldCFrame = CFrame.fromMatrix(p1, cf.ZVector, cf.YVector)
	else
		s._a0.WorldPosition, s._a1.WorldPosition = p0, p1
	end
	local ww = w * s.widthK
	b.Width0, b.Width1 = ww, ww
end

local function kitAlpha(s)
	local t = math.clamp(s._tr, 0, 1)
	if s._h then
		if not s._h.released then
			s._h:SetTransparency(t)
		end
	elseif s._beam then
		s._beam.Transparency = NumberSequence.new(t)
	end
end

KitStand.__index = function(s, k)
	if k == "CFrame" then
		return s._cf
	elseif k == "Position" then
		return s._cf.Position
	elseif k == "Size" then
		return s._size
	elseif k == "Transparency" then
		return s._tr
	elseif k == "Color" then
		return s._color
	elseif k == "Parent" then
		return if s._dead then nil else Workspace
	end
	return KitStand[k]
end

KitStand.__newindex = function(s, k, v)
	if s._dead then
		return
	end
	if k == "CFrame" then
		s._cf = v
		kitDraw(s)
	elseif k == "Size" then
		s._size = v
		kitDraw(s)
	elseif k == "Transparency" then
		s._tr = v
		kitAlpha(s)
	elseif k == "Color" then
		s._color = v
		if s._h then
			if not s._h.released then
				s._h:SetColor(v)
			end
		elseif s._beam then
			s._beam.Color = ColorSequence.new(v)
		end
	elseif k ~= "Parent" then
		rawset(s, k, v) -- Material, Shape, Name ...: kept, not drawn
	end
end

function KitStand.Destroy(s)
	if s._dead then
		return
	end
	s._dead = true
	if s._h then
		pcall(function()
			s._h:Release()
		end)
	end
	if s._beam then
		s._beam:Destroy()
		s._a0:Destroy()
		s._a1:Destroy()
	end
end

function KitStand.GetAttribute()
	return nil
end

function KitStand.SetAttribute() end

-- The drawn instance for a law 11 probe: the pooled mesh, or the stand-in itself (its box) for a Beam.
local function kitDrawn(p)
	if typeof(p) ~= "Instance" and p._h and not p._h.released and p._h.Part then
		return p._h.Part
	end
	return p
end

-- opts: { castId, quality, lifetime, fallback, axis, outline, outlineColor, emission, brightness, unlit, zOffset, widthK, name }
local function kitStand(kind, color, material, opts)
	opts = opts or {}
	local s = { kind = kind, axis = opts.axis or false, widthK = opts.widthK or 1, _size = Vector3.one, _cf = KIT_PARK, _tr = 1,
		_color = color, _dead = false, _h = false, _beam = false, _a0 = false, _a1 = false }
	if s.axis == false then
		s.axis = nil
	end
	local meshName = KIT_MESH[kind]
	if meshName and Pool then
		local energy = KIT_ENERGY[material] == true
		local ok, h = pcall(Pool.Acquire, meshName, { castId = opts.castId, quality = opts.quality, lifetime = opts.lifetime or 40,
			material = if energy then material else Enum.Material.Neon, color = color, outline = opts.outline or false,
			outlineColor = opts.outlineColor, transparency = 1, size = Vector3.one, cframe = KIT_PARK })
		if ok and h then
			if not energy and material then
				h.Part.Material = material
			end
			s._h = h
		end
	end
	if not s._h then
		local fb = if meshName then opts.fallback else kind
		if fb ~= "flat" and fb ~= "ribbon" then
			return nil
		end
		s.kind = fb
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "KitStandA0", "KitStandA1"
		a0.Parent, a1.Parent = Workspace.Terrain, Workspace.Terrain
		local b = Instance.new("Beam")
		b.Name = opts.name or "KitStand"
		b.Attachment0, b.Attachment1 = a0, a1
		b.FaceCamera = fb == "ribbon"
		b.Segments = 1
		local glow = opts.emission or (if material == Enum.Material.Neon then 0.6 else 0)
		b.LightEmission = glow
		b.LightInfluence = if glow > 0 or opts.unlit then 0 else 1
		b.Brightness = if glow > 0 then (opts.brightness or 4) else 1
		b.ZOffset = opts.zOffset or 0
		b.Color = ColorSequence.new(color)
		b.Transparency = NumberSequence.new(1)
		b.Width0, b.Width1 = 0, 0
		b.Parent = Workspace.Terrain
		s._beam, s._a0, s._a1 = b, a0, a1
	end
	return setmetatable(s, KitStand)
end

-- BulkMoveTo for a list that may hold stand-ins.
local function kitBulkMove(parts, frames)
	local ps, fs = {}, {}
	for i, p in parts do
		if typeof(p) == "Instance" then
			table.insert(ps, p)
			table.insert(fs, frames[i])
		else
			p.CFrame = frames[i]
		end
	end
	if #ps > 0 then
		Workspace:BulkMoveTo(ps, fs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local strokeSerial = 0

-- A cast-owned kit stand-in, or the old Part when the pool refuses.
local function kitOrPart(st, kind, name, shape, color, material, parent, opts)
	opts = opts or {}
	opts.castId = opts.castId or st.castId
	opts.quality = opts.quality or st.quality
	return kitStand(kind, color, material, opts) or newPart(name, shape, color, material, parent)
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

local socketCache = setmetatable({}, { __mode = "k" })
local function findAttachment(model, name)
	if not model then
		return nil
	end
	local cache = socketCache[model]
	if not cache then
		cache = {}
		socketCache[model] = cache
	end
	local found = cache[name]
	if found and found.Parent then
		return found
	end
	found = model:FindFirstChild(name, true)
	found = if found and found:IsA("Attachment") then found else nil
	cache[name] = found
	return found
end

local function avatarParts(userId)
	local owner = Players:GetPlayerByUserId(userId)
	local character = owner and owner.Character
	if not character then
		return nil
	end
	return character, character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"), character:FindFirstChild("HumanoidRootPart")
end

local function casterRoot(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		return model and model.PrimaryPart and model.PrimaryPart.CFrame
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent(), inkParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal", "CastDirectorFx" } do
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
	params.RespectCanCollide = true
	-- Skip any hit on a mob, boss or other Humanoid body (S29 found its stroke floors landing on mob bodies).
	for _ = 1, 4 do
		local hit = Workspace:Raycast(position + UP * 6, -UP * 40, params)
		if not hit then
			return position
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		local body = nil
		while model and model ~= Workspace do
			if model:FindFirstChildOfClass("Humanoid") or model:FindFirstChildOfClass("AnimationController") or model:GetAttribute("EnemyId") ~= nil then
				body = model
			end
			model = if model.Parent then model.Parent:FindFirstAncestorOfClass("Model") else nil
		end
		if not body then
			return hit.Position
		end
		table.insert(exclude, body)
		params.FilterDescendantsInstances = exclude
	end
	return position
end

-- ── Cast performance: the AtlasPetRig crane, keyed by channel ───────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance: every articulation group turns about its own pivot, children follow,
-- and a root motion can lift, pitch or spin the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group (beak up, wing leading edge up); positive yaw turns it left; positive roll lowers the left side.
local CHANNELS = table.freeze({
	spine = "Body",
	head = "Head", -- the neck's top and skull
	beak = "FaceJaw", -- the brush: the beak carries every stroke
	legL = "LegL",
	legR = "LegR",
	wingL = "WingL",
	wingR = "WingR",
	tail = "Tail",
	brush = "Emitter", -- the beak tip (CastOrigin)
})
S38.CHANNELS = CHANNELS
local GROUP_CHANNEL = {}
for channel, group in CHANNELS do
	GROUP_CHANNEL[group] = channel
end

-- The rebuilt skinned rig (ChimecrestRig, BodyPlanPose "bird", cloud since rebuild b05): the same channels map to bones
-- with weights. Bones BodyPlanPose drives are multiplied onto its pose, the rest written absolutely and reset when no
-- cast poses them (S13 on HaildrumRig, S07 on SwitchstepRig). Model-space rotations, as on the atlas body. Wing rolls are
-- scaled into the rig's deform-checked range; the crane has no tail or jaw bone (tail is dropped, beak rides the head).
local RIG_CHANNELS = table.freeze({
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.55 }, { "Head", 0.6 } },
	beak = { { "Head", 0.4 } },
	legL = { { "LegL", 0.8 } },
	legR = { { "LegR", 0.8 } },
	wingL = { { "WingL", 0.65 }, { "WristL", 0.3 } },
	wingR = { { "WingR", 0.65 }, { "WristR", 0.3 } },
})
S38.RIG_CHANNELS = RIG_CHANNELS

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

local BodyPlanPose = optional(SharedFolder:FindFirstChild("Pets"), "BodyPlanPose")

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

local boneRigs = setmetatable({}, { __mode = "k" })
local function boneRigOf(model)
	local cached = boneRigs[model]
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
		boneRigs[model] = false
		return nil
	end
	local driven = {}
	local ok, profile = false, nil
	if BodyPlanPose and BodyPlanPose.Has and BodyPlanPose.Has(KIT_ID) then
		ok, profile = pcall(BodyPlanPose.Get, KIT_ID)
	end
	for _, name in (ok and profile and profile.drives) or {} do
		driven[name] = true
	end
	local pivotInv = model:GetPivot():Inverse()
	local rig = { bones = {}, scale = (ok and profile and profile.Scale) or 1, touched = {}, model = model }
	local function entry(name)
		local bone = bones[name]
		if not bone then
			return nil
		end
		if not rig.bones[name] then
			local rest = pivotInv * restWorld(bone)
			rig.bones[name] = { bone = bone, basis = rest.Rotation, inv = rest.Rotation:Inverse(), driven = driven[name] == true, origin = rest.Position }
		end
		return rig.bones[name]
	end
	for _, list in RIG_CHANNELS do
		for _, pair in list do
			entry(pair[1])
		end
	end
	rig.root = entry("Root") or entry("Body")
	boneRigs[model] = rig
	return rig
end

local function writeBone(rig, e, delta, seen)
	local local_ = e.inv * delta * e.basis
	if e.driven then
		e.bone.Transform = e.bone.Transform * local_
	else
		e.bone.Transform = (seen[e.bone] or CFrame.identity) * local_
		seen[e.bone] = e.bone.Transform
		rig.touched[e.bone] = true
	end
end

-- Pose the skinned rig from the channel motion; reset bones no cast poses this frame.
local function applyRig(rig, motion)
	local seen = {}
	if motion then
		if motion.root and rig.root then
			local pivot = (motion.rootPivot or Vector3.zero) - rig.root.origin
			local root = motion.root
			root = CFrame.new(root.Position * rig.scale) * root.Rotation
			writeBone(rig, rig.root, CFrame.new(pivot) * root * CFrame.new(-pivot), seen)
		end
		for channel, list in RIG_CHANNELS do
			local m = motion[channel]
			if m then
				for _, pair in list do
					local e = rig.bones[pair[1]]
					if e then
						writeBone(rig, e, CFrame.identity:Lerp(m, pair[2]), seen)
					end
				end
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
S38.rigsPosed = setmetatable({}, { __mode = "k" })

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [channel] = CFrame }
local function applyPose(model, motion)
	local bonesRig = boneRigOf(model)
	if bonesRig then
		applyRig(bonesRig, motion)
		S38.rigsPosed[bonesRig] = true
		return
	end
	local rig = rigOf(model)
	if not rig then
		return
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
		local ch = GROUP_CHANNEL[g.name]
		local m = ch and motion[ch]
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

-- Pose accumulator keyed by channel: pose(motion, "wingL", cframe, weight) composes weighted rotations per mapped group.
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[channel] = if motion[channel] then motion[channel] * part else part
end

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- ── Cast state ───────────────────────────────────────────────────────────────────────────────────
local releaseBrush -- forward: the avatar brush prop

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
		windupAt = kit.windupAt or payload.acceptedAt,
		releaseAt = kit.releaseAt or payload.releaseAt,
		contactAt = kit.contactAt or kit.releaseAt,
		tailUntil = kit.tailUntil or (kit.releaseAt + 1),
		footprint = kit.footprint,
		parts = {},
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		flips = {},
		layers = {},
		extra = {},
		quality = "Full",
		pulses = {},
		resolved = false,
		started = clockOf(payload.castId),
	}
	for i, part in kit.parts or {} do
		st.parts[i] = part
	end
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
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
	for _, inst in st.extra do
		pcall(function()
			inst:Destroy()
		end)
	end
	table.clear(st.extra)
	releaseBrush(st)
	if st.soft and Soft then
		pcall(Soft.End, st.soft)
		st.soft = nil
	end
	casts[st.castId] = nil
end

-- Law 11: inside an active enemy warning, player ground layers keep 35% opacity. Tested at no lower than the floor (B7).
local function warningOpacity(position)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, true) -- any height: species art stands taller than 4 studs
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

local function fadeTo(transparency, opacity)
	return 1 - (1 - transparency) * opacity
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, camera.CFrame.Position)
end

-- A flat expanding ring on the floor (law 10 front of a disc or fan), pooled RingTorus in vermilion with an ink hull.
local function groundRing(st, center, r0, r1, t0, t1, color, thick, poolId)
	local h = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = color or VERMILION, outline = true, outlineColor = INK,
		size = Vector3.new(1, 0.104, 1) * 2 * r0, cframe = CFrame.new(0, -4096, 0) }, poolId)
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			h:SetTransparency(1)
			return true
		end
		local k = window(t, t0, t1)
		local r = r0 + (r1 - r0) * easeOut(k, 2.2)
		stamp(st, "groundRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, (thick or 0.9) * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.35))
		h:SetTransparency(fadeTo(math.clamp(k ^ 1.6, 0, 1), warningOpacity(center)))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- ── Brush strokes: solid ink slabs with a vermilion edge ──────────────────────────────────────────────
-- A Stroke lies in a plane frame (X across the page, Y up the page, Z toward the viewer). spec = { frame, path = { Vector2 },
-- widths = { number }, depth, rim, parent }. Segments are blocks along the path; vertex disks (cylinders on Z) round the
-- joints; the rim is a slightly larger vermilion Neon copy just behind the ink. Reveal(k) paints it from the start.
local Stroke = {}
Stroke.__index = Stroke

local DISK = CFrame.Angles(0, math.pi / 2, 0) -- cylinder axis (X) onto the plane normal (Z)

function Stroke.new(spec)
	local self = setmetatable({}, Stroke)
	self.frame = spec.frame
	self.path = spec.path
	self.widths = spec.widths
	self.depth = spec.depth or 1.4
	self.rim = spec.rim ~= false
	self.reveal = -1
	self.base = 0
	self.motion = CFrame.identity
	local cum = { 0 }
	for i = 2, #spec.path do
		cum[i] = cum[i - 1] + (spec.path[i] - spec.path[i - 1]).Magnitude
	end
	self.cum, self.length = cum, cum[#cum]
	local model = Instance.new("Model")
	model.Name = spec.name or "S38Stroke"
	self.model = model
	self.parts, self.kinds, self.local_ = {}, {}, {}
	local n = #spec.path
	self.segs, self.disks = {}, {}
	-- legacy-29 phase 2 (flat-stroke ruling): each segment is an ink GlassPane (SmoothPlastic) with its vermilion rim as a
	-- flat Beam in the page plane behind it; the panes run a quarter width past each joint, so no joint disks are drawn.
	-- A stroke owns its pool id: it outlives its cast in the hanging registry. A refused pane falls back to a flat ink Beam.
	strokeSerial += 1
	self.poolId = "S38ink#" .. strokeSerial
	self.kit = Pool ~= nil
	for i = 1, n - 1 do
		local body, rim
		if self.kit then
			body = kitStand("pane", INK, Enum.Material.SmoothPlastic, { castId = self.poolId, quality = spec.quality, lifetime = 60, fallback = "flat", name = "InkSegment" })
			rim = if self.rim then kitStand("flat", VERMILION, Enum.Material.Neon, { name = "InkEdge" }) else nil
		else
			body = newPart("InkSegment", Enum.PartType.Block, INK, Enum.Material.SmoothPlastic, model)
			rim = if self.rim then newPart("InkEdge", Enum.PartType.Block, VERMILION, Enum.Material.Neon, model) else nil
		end
		self.segs[i] = { body = body, rim = rim }
	end
	for i = 1, (if self.kit then 0 else n) do
		local body = newPart("InkJoint", Enum.PartType.Cylinder, INK, Enum.Material.SmoothPlastic, model)
		local rim = if self.rim then newPart("InkJointEdge", Enum.PartType.Cylinder, VERMILION, Enum.Material.Neon, model) else nil
		self.disks[i] = { body = body, rim = rim }
	end
	for _, s in self.segs do
		table.insert(self.parts, s.body)
		if s.rim then
			table.insert(self.parts, s.rim)
		end
	end
	for _, d in self.disks do
		table.insert(self.parts, d.body)
		if d.rim then
			table.insert(self.parts, d.rim)
		end
	end
	self.hidden = {}
	self.floors = {}
	model.Parent = spec.parent or inkParent()
	self:Reveal(0)
	return self
end

local function widthAt(self, i, f)
	local a, b = self.widths[i] or 2, self.widths[i + 1] or self.widths[i] or 2
	return a + (b - a) * f
end

-- Plane-space point at arc length s.
function Stroke:PointAt(s)
	local path, cum = self.path, self.cum
	s = math.clamp(s, 0, self.length)
	for i = 1, #path - 1 do
		if s <= cum[i + 1] or i == #path - 1 then
			local len = cum[i + 1] - cum[i]
			local f = if len > 1e-4 then (s - cum[i]) / len else 0
			return path[i]:Lerp(path[i + 1], math.clamp(f, 0, 1)), i, f
		end
	end
	return path[#path], #path - 1, 1
end

function Stroke:World(p2, z)
	return (self.frame * self.motion) * Vector3.new(p2.X, p2.Y, z or 0)
end

function Stroke:Head()
	local p = self:PointAt(self.length * math.max(0, self.reveal))
	return self:World(p, self.depth * 0.6)
end

-- Floor-projected points every `step` studs along the stroke (for generic strokes and burst placement).
function Stroke:Sample(count)
	local out = {}
	for i = 0, count - 1 do
		local s = self.length * (if count > 1 then i / (count - 1) else 0.5)
		table.insert(out, self:World((self:PointAt(s))))
	end
	return out
end

function Stroke:Reveal(k, force)
	if not self.model then
		return
	end
	k = clamp01(k)
	if not force and math.abs(k - self.reveal) < 1e-3 then
		return
	end
	self.reveal = k
	local base = self.frame * self.motion
	local L = self.length * k
	local path, cum, depth = self.path, self.cum, self.depth
	local parts, frames = {}, {}
	for i, s in self.segs do
		local a, b = path[i], path[i + 1]
		local len = cum[i + 1] - cum[i]
		local vis = math.clamp(L - cum[i], 0, len)
		if vis <= 0.02 or len <= 1e-3 then
			self.hidden[s.body] = true
			if s.rim then
				self.hidden[s.rim] = true
			end
		else
			self.hidden[s.body] = nil
			local d = (b - a) / len
			local w = widthAt(self, i, (vis / len) * 0.5)
			local mid = a + d * (vis * 0.5)
			local cf = base * CFrame.new(mid.X, mid.Y, if self.kit then (i % 2) * 0.06 else 0) * CFrame.Angles(0, 0, math.atan2(d.Y, d.X))
			local over = if self.kit then w * 0.5 else 0.05
			s.body.Size = Vector3.new(vis + over, w, depth)
			table.insert(parts, s.body)
			table.insert(frames, cf)
			if s.rim then
				self.hidden[s.rim] = nil
				s.rim.Size = Vector3.new(vis + over + 0.9, w + 0.9, depth * 0.5)
				table.insert(parts, s.rim)
				table.insert(frames, cf * CFrame.new(0, 0, -depth * 0.4))
			end
		end
	end
	local head, hi, hf = self:PointAt(L)
	for i, dsk in self.disks do
		local p, w
		if cum[i] <= L + 1e-3 then
			p, w = path[i], self.widths[i] or 2
		elseif i == hi + 1 and L > 0.02 then
			p, w = head, widthAt(self, hi, hf) -- the brush head rides the reveal front
		end
		if p and k > 0 then
			self.hidden[dsk.body] = nil
			local cf = base * CFrame.new(p.X, p.Y, 0) * DISK
			dsk.body.Size = Vector3.new(depth, w, w)
			table.insert(parts, dsk.body)
			table.insert(frames, cf)
			if dsk.rim then
				self.hidden[dsk.rim] = nil
				dsk.rim.Size = Vector3.new(depth * 0.5, w + 0.9, w + 0.9)
				table.insert(parts, dsk.rim)
				table.insert(frames, base * CFrame.new(p.X, p.Y, -depth * 0.4) * DISK)
			end
		else
			self.hidden[dsk.body] = true
			if dsk.rim then
				self.hidden[dsk.rim] = true
			end
		end
	end
	if #parts > 0 then
		kitBulkMove(parts, frames)
	end
	self.dirty = true
end

-- Re-place after a frame or motion change at the current reveal.
function Stroke:SetMotion(motion)
	self.motion = motion
	self:Reveal(self.reveal, true)
end

-- Base transparency (0 opaque) plus law 11 per part: any part whose own centre sits inside a live warning keeps <= 35%.
function Stroke:Apply(alpha, law11)
	if not self.model then
		return
	end
	self.base = clamp01(alpha)
	for _, p in self.parts do
		local value = 1
		if not self.hidden[p] then
			local floor = 0
			if law11 then
				floor = 1 - warningOpacity(p.Position)
			end
			value = math.max(self.base, floor)
		end
		if math.abs(p.Transparency - value) > 0.004 then
			p.Transparency = value
		end
	end
end

function Stroke:SetRimColor(color)
	for _, s in self.segs do
		if s.rim then
			s.rim.Color = color
		end
	end
	for _, d in self.disks do
		if d.rim then
			d.rim.Color = color
		end
	end
end

function Stroke:Destroy()
	for _, p in self.parts or {} do
		if typeof(p) ~= "Instance" then
			p:Destroy()
		end
	end
	if self.poolId and Pool and Pool.ReleaseCast then
		pcall(Pool.ReleaseCast, self.poolId)
	end
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
end

-- An upright page across `dir`, standing at `floor`, leaning back `lean` degrees (Z faces the caster side).
local function pageFrame(floor, dir, lean, lift)
	local right = rightOf(dir)
	local a = rad(lean or 15)
	local up = UP * math.cos(a) + dir * math.sin(a)
	return CFrame.fromMatrix(floor + UP * (lift or 0.8), right, up)
end

-- A banked ribbon lying along `dir` (X along the lane, Z up and back toward the follow camera by `bank` degrees).
local function ribbonFrame(origin, dir, bank, height)
	local a = rad(bank or 30)
	local z = UP * math.cos(a) - dir * math.sin(a)
	local y = z:Cross(dir)
	return CFrame.fromMatrix(origin + UP * (height or 3.5), dir, y, z)
end

local function v2(list)
	local out = {}
	for i, p in list do
		out[i] = Vector2.new(p[1], p[2])
	end
	return out
end

-- ── The hanging strokes (Hook "Brushwork") ───────────────────────────────────────────────────────────
-- Each painted stroke registers here keyed by its cast and footprint part. The server's planting Mark CastVerb (ground
-- objects kind Stroke) attaches echo ids to the nearest registered stroke of that cast and part and sets its expiry
-- (planted + lifetime). A detonation of any of its echoes bursts the stroke (shards fly, ink geysers rise at each echo,
-- one StrokeBurst bake). Planting that arrives with no registered stroke waits 0.5 s, then a generic stroke is drawn
-- through its points.
local hanging = {} -- list of entries
local byEcho = {} -- echo id -> entry
local pendingPlants = {} -- "castId|part" -> { first = clock, items = { { echo, pos, expires } } }
local knownIds = {} -- castId -> true for S38 casts this client saw (dropped after 30 s)

local function entryKey(castId, part)
	return tostring(castId) .. "|" .. tostring(part or 1)
end

local function attachEcho(entry, item)
	if not entry.echoes[item.echo] then
		entry.echoes[item.echo] = item.pos
		entry.echoCount += 1
	end
	byEcho[item.echo] = entry
	if item.expires then
		entry.expiresAt = if entry.planted then math.max(entry.expiresAt, item.expires) else item.expires
		entry.planted = true
	end
end

local function hang(stroke, castId, part, opts)
	opts = opts or {}
	local entry = {
		stroke = stroke,
		castId = castId,
		part = part or 1,
		born = inkNow(),
		expiresAt = inkNow() + (opts.life or 4.4),
		planted = false,
		echoes = {},
		echoCount = 0,
		bob = hash(#hanging + stroke.length) * 6,
		quality = opts.quality or "Full",
		floorY = opts.floorY,
	}
	table.insert(hanging, entry)
	local key = entryKey(castId, entry.part)
	local pending = pendingPlants[key]
	if pending then
		pendingPlants[key] = nil
		for _, item in pending.items do
			attachEcho(entry, item)
		end
	end
	return entry
end

local function nearestEntry(castId, part, pos)
	local best, bestD
	for _, entry in hanging do
		if entry.castId == castId and entry.part == part and not entry.burstAt then
			for _, p in entry.stroke:Sample(5) do
				local d = flat(p - pos).Magnitude
				if not bestD or d < bestD then
					best, bestD = entry, d
				end
			end
		end
	end
	return best
end

local function inkPlanted(payload, target)
	stats.plants += 1
	local pos = if typeof(target.from) == "Vector3" then target.from else payload.origin
	local item = { echo = target.echo, pos = pos, expires = (payload.at or serverNow()) + (target.duration or 4) }
	local part = payload.part or 1
	local entry = nearestEntry(payload.castId, part, pos)
	if entry then
		attachEcho(entry, item)
		return
	end
	local key = entryKey(payload.castId, part)
	local pending = pendingPlants[key]
	if not pending then
		pending = { first = inkNow(), castId = payload.castId, part = part, items = {} }
		pendingPlants[key] = pending
	end
	table.insert(pending.items, item)
end

local burstEntry -- forward

local function inkDetonated(payload, target)
	stats.detonations += 1
	local entry = byEcho[target.echo]
	if not entry then
		-- A plant still pending: drop it (its stroke never drew).
		for key, pending in pendingPlants do
			for i, item in pending.items do
				if item.echo == target.echo then
					table.remove(pending.items, i)
					if #pending.items == 0 then
						pendingPlants[key] = nil
					end
					return
				end
			end
		end
		return
	end
	byEcho[target.echo] = nil
	entry.detonated = entry.detonated or {}
	local pos = entry.echoes[target.echo] or (typeof(target.from) == "Vector3" and target.from) or nil
	table.insert(entry.detonated, { pos = pos, skipped = target.skipped == true })
	if not entry.burstAt then
		burstEntry(entry, payload.castId, target.skipped == true)
	end
end

-- A generic stroke through planted points (an observer who missed the cast, or a late plant): a banked ribbon 3 up.
local function genericStroke(points, quality)
	if #points == 0 then
		return nil
	end
	local centre = Vector3.zero
	for _, p in points do
		centre += p
	end
	centre /= #points
	local axis = -Vector3.zAxis
	local far = 0
	for _, p in points do
		local d = flat(p - centre)
		if d.Magnitude > far then
			far, axis = d.Magnitude, d.Unit
		end
	end
	local half = math.max(2.5, far)
	local frame = ribbonFrame(centre - axis * half, axis, 30, 3)
	local path, widths = {}, {}
	local n = 5
	for i = 0, n - 1 do
		local u = (i / (n - 1)) * half * 2
		table.insert(path, Vector2.new(u, math.sin(i * 1.7) * 0.5))
		table.insert(widths, if i == 0 then 3.6 elseif i == n - 1 then 1 else 2.8)
	end
	stats.generic += 1
	return Stroke.new({ frame = frame, path = path, widths = widths, depth = 1, rim = quality ~= "Reduced", name = "S38GenericStroke" })
end

-- Ink geysers and the burst, owned by the entry (not by any cast), released when the burst ends.
function burstEntry(entry, castId, skipped)
	local now = inkNow()
	entry.burstAt = now
	entry.skipped = skipped
	if skipped then
		return
	end
	local stroke = entry.stroke
	-- Shards: every part flies off the plane and up, spinning.
	entry.shards = {}
	for i, p in stroke.parts do
		local off = p.Position - stroke:World((stroke:PointAt(stroke.length * 0.5)))
		local outward = if off.Magnitude > 1e-3 then off.Unit else UP
		entry.shards[i] = {
			part = p,
			from = p.CFrame,
			vel = outward * (6 + 10 * hash(i * 3.1)) + UP * (14 + 16 * hash(i * 7.3)),
			spin = Vector3.new(hash(i) - 0.5, hash(i * 2) - 0.5, hash(i * 5) - 0.5) * 14,
		}
	end
	-- One species StrokeBurst bake at the stroke's middle (core flash, vermilion sparks, ink shards and smoke).
	local mid = stroke:World(stroke:PointAt(stroke.length * 0.5))
	local size = math.clamp(stroke.length * 1.6, 24, 70)
	speciesBurst(nil, "StrokeBurst", { at = cameraFacing(mid), size = size, lifetime = 0.9, color = TINT, quality = entry.quality }, castId)
	-- Ink geysers: an upright ink blade with a vermilion edge rising at each sampled point (planted echoes when known).
	local points = {}
	for _, d in entry.detonated or {} do
		if d.pos then
			table.insert(points, d.pos)
		end
	end
	if #points == 0 then
		for _, p in stroke:Sample(math.clamp(math.floor(stroke.length / 9) + 1, 2, 6)) do
			table.insert(points, p)
		end
	end
	local maxGeysers = if entry.quality == "Reduced" then 3 else 8
	entry.geysers = {}
	local folder = inkParent()
	for i, p in points do
		if i > maxGeysers then
			break
		end
		local floor = Vector3.new(p.X, entry.floorY or p.Y, p.Z)
		-- legacy-29 phase 2: an ink GlassPane blade, a flat vermilion Beam edge behind it and a white BeamCylinder core
		local gopts = { castId = stroke.poolId, quality = entry.quality, lifetime = 60 }
		local body = (stroke.kit and kitStand("pane", INK, Enum.Material.SmoothPlastic, { castId = gopts.castId, quality = gopts.quality, lifetime = 60, fallback = "flat" }))
			or newPart("InkGeyser", Enum.PartType.Block, INK, Enum.Material.SmoothPlastic, folder)
		local edge = (stroke.kit and kitStand("flat", VERMILION, Enum.Material.Neon, { name = "InkGeyserEdge" }))
			or newPart("InkGeyserEdge", Enum.PartType.Block, VERMILION, Enum.Material.Neon, folder)
		local core = (stroke.kit and kitStand("bar", CORE, Enum.Material.Neon, { castId = gopts.castId, quality = gopts.quality, lifetime = 60, axis = "Y", fallback = "ribbon" }))
			or newPart("InkGeyserCore", Enum.PartType.Block, CORE, Enum.Material.Neon, folder)
		table.insert(entry.geysers, { body = body, edge = edge, core = core, at = floor, height = 12 + 8 * hash(i * 9.7 + stroke.length), lean = (hash(i * 4.4) - 0.5) * 30 })
	end
end

local function updateEntry(entry, now, index)
	local stroke = entry.stroke
	if entry.burstAt then
		if entry.skipped then
			local k = window(now, entry.burstAt, entry.burstAt + 0.3)
			stroke:Apply(k, true)
			return k < 1
		end
		local HOLD = 0.5 -- the finished stroke stays readable, glowing, while its geysers rise; then it shatters
		local k = window(now, entry.burstAt + HOLD, entry.burstAt + HOLD + 0.5)
		-- shards
		local parts, frames = {}, {}
		for _, s in entry.shards do
			local tt = math.max(0, now - entry.burstAt - HOLD)
			local pos = s.from.Position + s.vel * tt + Vector3.new(0, -30 * tt * tt, 0)
			table.insert(parts, s.part)
			table.insert(frames, CFrame.new(pos) * s.from.Rotation * CFrame.Angles(s.spin.X * tt, s.spin.Y * tt, s.spin.Z * tt))
		end
		if #parts > 0 then
			kitBulkMove(parts, frames)
		end
		local age = now - entry.burstAt
		stroke:SetRimColor(if age < 0.08 or (age > 0.16 and age < 0.22) then CORE else VERMILION_HOT)
		stroke:Apply(clamp01(k ^ 1.3), true)
		-- geysers: rise 0.08 s, hold, sink and fade by 0.75 s
		local g = window(now, entry.burstAt, entry.burstAt + 0.08)
		local fade = window(now, entry.burstAt + 0.45, entry.burstAt + 0.95)
		local gp, gf = {}, {}
		for _, gy in entry.geysers or {} do
			local h = gy.height * easeOut(g, 2) * (1 - 0.4 * fade)
			local w = 2.4 * (1 - 0.5 * fade)
			local frame = CFrame.new(gy.at) * CFrame.Angles(0, rad(gy.lean * 3), rad(gy.lean)) * CFrame.new(0, h * 0.5, 0)
			gy.body.Size = Vector3.new(w, math.max(0.1, h), 0.9)
			gy.edge.Size = Vector3.new(w + 0.8, math.max(0.1, h + 0.6), 0.45)
			gy.core.Size = Vector3.new(w * 0.35, math.max(0.1, h * 0.3), 0.95)
			table.insert(gp, gy.body)
			table.insert(gf, frame)
			table.insert(gp, gy.edge)
			table.insert(gf, frame * CFrame.new(0, 0, -0.45))
			table.insert(gp, gy.core)
			table.insert(gf, frame * CFrame.new(0, h * 0.35, 0.1))
			local law = warningOpacity(gy.at + UP * 0.5)
			gy.body.Transparency = fadeTo(fade, law)
			gy.edge.Transparency = fadeTo(fade, law)
			gy.core.Transparency = fadeTo(clamp01(fade * 1.6 + window(now, entry.burstAt + 0.05, entry.burstAt + 0.2)), law)
		end
		if #gp > 0 then
			kitBulkMove(gp, gf)
		end
		if k >= 1 and fade >= 1 and now > entry.burstAt + HOLD + 0.5 then
			for _, gy in entry.geysers or {} do
				gy.body:Destroy()
				gy.edge:Destroy()
				gy.core:Destroy()
			end
			entry.geysers = nil
			return false
		end
		return true
	end
	-- Hanging: a slow bob, fade out over the last 0.4 s of the planted lifetime.
	if entry.painting then
		return true -- the move script still owns the reveal
	end
	local fade = window(now, entry.expiresAt - 0.4, entry.expiresAt)
	stroke:Apply(fade, true)
	return now < entry.expiresAt
end

local function updateInk()
	local now = inkNow()
	for i = #hanging, 1, -1 do
		local entry = hanging[i]
		local ok, keep = pcall(updateEntry, entry, now, i)
		if not ok then
			noteError(keep)
			keep = false
		end
		if not keep then
			for echo, e in byEcho do
				if e == entry then
					byEcho[echo] = nil
				end
			end
			entry.stroke:Destroy()
			for _, gy in entry.geysers or {} do
				gy.body:Destroy()
				gy.edge:Destroy()
				gy.core:Destroy()
			end
			table.remove(hanging, i)
		end
	end
	-- Plants with no stroke after 0.5 s: draw a generic stroke through their points (S38 casts only).
	for key, pending in pendingPlants do
		if now - pending.first > 0.5 then
			pendingPlants[key] = nil
			if knownIds[pending.castId] then
				local points = {}
				for _, item in pending.items do
					table.insert(points, item.pos)
				end
				local stroke = genericStroke(points, "Full")
				if stroke then
					stroke:Reveal(1, true)
					local entry = hang(stroke, pending.castId, pending.part, { life = 4 })
					for _, item in pending.items do
						attachEcho(entry, item)
					end
				end
			end
		end
	end
end

-- Paint a stroke over [t0, t1] on the cast clock with a white-hot brush head and an ink thread from the brush tip, then
-- hand it to the hanging registry (castId, part). Returns the layer.
local brushTip -- forward

local function paintLayer(st, stroke, t0, t1, part, opts)
	opts = opts or {}
	local entry = nil
	local head = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * 1.6, cframe = CFrame.new(0, -4096, 0) })
	local thread = newPart("InkThread", Enum.PartType.Block, INK, Enum.Material.SmoothPlastic, propParent())
	table.insert(st.extra, thread)
	stroke:Apply(0, true)
	return function(t)
		if t < t0 then
			stroke:Reveal(0)
			stroke:Apply(0, true)
			hide(head)
			thread.Transparency = 1
			return true
		end
		local k = if opts.ease then opts.ease(window(t, t0, t1)) else easeOut(window(t, t0, t1), 1.6)
		stroke:Reveal(k)
		stroke:Apply(0, true)
		stamp(st, opts.name or "stroke", stroke.length * k)
		local hp = stroke:Head()
		local live = t <= t1 + 0.06
		if head then
			if live then
				local w = (opts.headSize or 1.6) * (1 + 0.6 * math.sin(t * 40) ^ 2)
				head:SetSize(Vector3.one * w)
				head:PivotTo(CFrame.new(hp))
				head:SetTransparency(fadeTo(0.05, warningOpacity(hp)))
			else
				free(st, head)
				head = nil
			end
		end
		local tip = brushTip and brushTip(st)
		if live and tip and opts.thread ~= false then
			local d = hp - tip
			local len = d.Magnitude
			if len > 0.2 then
				thread.Size = Vector3.new(0.22, 0.22, len)
				thread.CFrame = CFrame.lookAt(tip + d * 0.5, hp)
				thread.Transparency = fadeTo(0.15, warningOpacity(tip + d * 0.5))
			end
		else
			thread.Transparency = 1
		end
		if t > t1 and not entry then
			if opts.onDone then
				opts.onDone(stroke)
			end
			if not opts.noHang then
				entry = hang(stroke, st.castId, part or 1, { quality = st.quality, floorY = opts.floorY })
			end
		end
		local keep = not entry and not (opts.noHang and t > t1 + 0.06)
		if not keep then
			thread.Transparency = 1
			if head then
				free(st, head)
				head = nil
			end
		end
		return keep
	end
end

-- ── The avatar's calligraphy brush (manual casts) ────────────────────────────────────────────────────
local BRUSH_TIP = Vector3.new(0, -3.4, 0) -- local, bristle tip
local brushes = {} -- castId -> { model, parts }

local function brushFor(st)
	if st.kind ~= "avatar" then
		return nil
	end
	local b = brushes[st.castId]
	if b then
		return b
	end
	local model = Instance.new("Model")
	model.Name = "S38Brush"
	local handle = kitOrPart(st, "bar", "BrushHandle", Enum.PartType.Cylinder, Color3.fromRGB(176, 132, 74), Enum.Material.SmoothPlastic, model, { axis = "X" })
	local band = newPart("BrushBand", Enum.PartType.Cylinder, VERMILION, Enum.Material.Neon, model)
	local ferrule = newPart("BrushFerrule", Enum.PartType.Cylinder, BRONZE, Enum.Material.Metal, model)
	local bristle = kitOrPart(st, "orb", "BrushBristle", Enum.PartType.Ball, INK, Enum.Material.SmoothPlastic, model)
	local tipPart = kitOrPart(st, "orb", "BrushTip", Enum.PartType.Ball, INK, Enum.Material.SmoothPlastic, model)
	model.Parent = propParent()
	b = {
		model = model,
		parts = { handle, band, ferrule, bristle, tipPart },
		specs = {
			{ size = Vector3.new(4.2, 0.42, 0.42), cf = CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2) },
			{ size = Vector3.new(0.3, 0.5, 0.5), cf = CFrame.new(0, 2.2, 0) * CFrame.Angles(0, 0, math.pi / 2) },
			{ size = Vector3.new(0.5, 0.6, 0.6), cf = CFrame.new(0, -1.6, 0) * CFrame.Angles(0, 0, math.pi / 2) },
			{ size = Vector3.new(1.1, 1.6, 1.1), cf = CFrame.new(0, -2.4, 0) },
			{ size = Vector3.new(0.5, 0.9, 0.5), cf = CFrame.new(0, -3.1, 0) },
		},
		frame = CFrame.new(0, -4096, 0),
		owner = st.castId,
	}
	for i, p in b.parts do
		p.Size = b.specs[i].size
		p.Transparency = 0
	end
	brushes[st.castId] = b
	table.insert(st.extra, model)
	return b
end

local function brushFrame(st)
	local b = brushFor(st)
	if not b then
		return nil
	end
	local _, hand = avatarParts(st.userId)
	if not hand then
		return nil
	end
	-- Held like a calligraphy brush: handle up through the fist, bristles down and forward.
	local frame = hand.CFrame * CFrame.new(0, -0.4, -0.3) * CFrame.Angles(rad(-35), 0, 0)
	b.frame = frame
	local frames = {}
	for i, spec in b.specs do
		frames[i] = frame * spec.cf
	end
	kitBulkMove(b.parts, frames)
	local law = warningOpacity(frame.Position)
	for _, p in b.parts do
		p.Transparency = fadeTo(0, law)
	end
	return frame
end

function brushTip(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local a = findAttachment(model, "CastOrigin")
		if a then
			return a.WorldPosition
		end
		local b = model and model:FindFirstChild("CastOrigin", true)
		if b and b:IsA("Bone") then
			return b.TransformedWorldCFrame.Position
		end
		local root = casterRoot(st)
		return root and (root.Position + UP * 5) or nil
	end
	local b = brushes[st.castId]
	if b then
		return b.frame * BRUSH_TIP
	end
	local _, hand = avatarParts(st.userId)
	return hand and hand.Position or nil
end

function releaseBrush(st)
	local b = brushes[st.castId]
	if b then
		brushes[st.castId] = nil
		for _, p in b.parts do
			if typeof(p) ~= "Instance" then
				p:Destroy()
			end
		end
		b.model:Destroy()
	end
end

-- The brush layer: avatar casts carry the brush through the whole cast; pet casts wet the beak with an ink bead.
local function brushLayer(st)
	if st.kind == "avatar" then
		addLayer(st, function(t)
			brushFrame(st)
			return t < st.tailUntil
		end)
		return
	end
	local bead = mesh(st, "SphereShell", { material = Enum.Material.Neon, color = VERMILION, outline = true, outlineColor = INK, size = Vector3.one * 0.9, cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if not bead then
			return false
		end
		local tip = brushTip(st)
		local k = window(t, st.windupAt, st.windupAt + 0.12) * (1 - window(t, st.tailUntil - 0.2, st.tailUntil))
		if tip and k > 0 then
			bead:SetSize(Vector3.one * (0.7 + 0.5 * k))
			bead:PivotTo(CFrame.new(tip))
			bead:SetTransparency(fadeTo(1 - k, warningOpacity(tip)))
		else
			hide(bead)
		end
		return t < st.tailUntil
	end)
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

local function partFootprint(st, index)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[index or 1]
	end
	return fp
end

local function partAt(st, index)
	local part = st.parts[index or 1]
	return if part and type(part.at) == "number" then part.at else st.contactAt
end

-- Centre a `ring` plant uses: disc/ring origin, or fan vertex + 0.55 radius along the fan's aim.
local function ringCentre(fp, fallbackDir)
	local dir = unitFlat(fp.direction or fallbackDir, fallbackDir)
	if fp.kind == "fan" then
		return fp.origin + dir * ((fp.radius or 24) * 0.55), dir
	end
	return fp.origin, dir
end

-- A flat ink wash on the floor (law 10 front): `n` thin slabs fanning or tiling the footprint, ink at 45% then fading.
local function inkWash(st, centre, dir, kind, size, t0, t1, opts)
	opts = opts or {}
	local folder = propParent()
	local slabs = {}
	local n = if st.quality == "Reduced" then 4 else (opts.count or 7)
	for i = 1, n do
		local p = newPart("InkWash", Enum.PartType.Block, INK_WASH, Enum.Material.SmoothPlastic, folder)
		table.insert(st.extra, p)
		slabs[i] = p
	end
	local right = rightOf(dir)
	return function(t)
		if t < t0 then
			return true
		end
		local k = window(t, t0, t1)
		local grow = easeOut(window(t, t0, t0 + 0.12), 2)
		local frames = {}
		for i, p in slabs do
			local f = (i - 0.5) / n
			local cf
			if kind == "fan" then
				local half = rad((opts.angle or 120) * 0.5) * 0.92
				local a = -half + f * half * 2
				local d = dir * math.cos(a) + right * math.sin(a)
				local r = size * grow
				p.Size = Vector3.new(r * (math.pi * (opts.angle or 120) / 180) / n * 1.15, 0.12, r)
				cf = CFrame.lookAt(centre + d * (r * 0.5) + UP * 0.14, centre + d * r + UP * 0.14)
			elseif kind == "lane" then
				local len = size / n
				p.Size = Vector3.new((opts.width or 20) * (0.3 + 0.7 * grow), 0.12, len * 1.05)
				cf = CFrame.lookAt(centre + dir * (len * (i - 0.5)) + UP * 0.14, centre + dir * (len * i) + UP * 0.14)
			else -- disc: radial petals
				local a = f * math.pi * 2
				local d = dir * math.cos(a) + right * math.sin(a)
				local r = size * grow
				p.Size = Vector3.new(r * 2 * math.pi / n * 0.62, 0.12, r)
				cf = CFrame.lookAt(centre + d * (r * 0.5) + UP * 0.14, centre + d * r + UP * 0.14)
			end
			frames[i] = cf
			p.Transparency = fadeTo(0.45 + 0.55 * clamp01(k ^ 1.5), warningOpacity(cf.Position))
		end
		Workspace:BulkMoveTo(slabs, frames, Enum.BulkMoveMode.FireCFrameChanged)
		stamp(st, opts.name or "inkWash", size * grow * (1 - k))
		return k < 1
	end
end

-- Ink drops flung from `from` to points across a footprint (M1 barrage), landing with small splats.
local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local ok, field = pcall(Soft.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY,
				hotTint = VERMILION, warning = function(pos)
					return warningOpacity(pos)
				end, onError = function(err)
					stats.errors += 1
					stats.lastError = "soft: " .. tostring(err)
				end })
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

local function inkDrops(st, fromFn, points, t0, t1)
	local folder = propParent()
	local drops = {}
	local field = softField(st)
	for i, p in points do
		local d = newPart("InkDrop", Enum.PartType.Ball, INK, Enum.Material.SmoothPlastic, folder)
		local e = newPart("InkDropEdge", Enum.PartType.Ball, VERMILION, Enum.Material.Neon, folder)
		table.insert(st.extra, d)
		table.insert(st.extra, e)
		drops[i] = { d = d, e = e, to = floorBelow(p), delay = (i - 1) * 0.01, size = 1.2 + 0.8 * hash(i * 2.7) }
		-- retrofit G03: in flight each drop is a Soft.Glob (ink SphereShell core, vermilion shine and glints, ink trail);
		-- the old balls only draw the flat splat once it lands (floor art)
		local core = field and mesh(st, "SphereShell", { material = Enum.Material.SmoothPlastic, color = INK_WASH, outline = false, transparency = 1,
			size = Vector3.one })
		local shine = core and mesh(st, "SphereShell", { material = Enum.Material.Neon, color = VERMILION, outline = false, transparency = 1,
			size = Vector3.one }) or nil
		if core and shine then
			drops[i].glob = Soft.Glob(field, { colour = INK, size = drops[i].size, core = core, shine = shine, glint = VERMILION })
		end
	end
	local from
	return function(t)
		if t < t0 then
			from = fromFn() or from
			return true
		end
		from = from or fromFn() or drops[1].to
		local alive = false
		for _, dr in drops do
			local k = window(t, t0 + dr.delay, t1 + dr.delay)
			local pos = from:Lerp(dr.to, k) + UP * (6 * 4 * k * (1 - k))
			local splat = window(t, t1 + dr.delay, t1 + dr.delay + 0.25)
			local s = dr.size * (if k >= 1 then (1 + 1.4 * easeOut(splat, 2)) else 1)
			if dr.glob then
				if k < 1 then
					Soft.GlobPlace(dr.glob, pos, s, warningOpacity(pos))
				else
					Soft.GlobHide(dr.glob)
				end
			end
			dr.d.Size = if k >= 1 then Vector3.new(s * 1.6, 0.2, s * 1.6) else Vector3.one * s
			dr.e.Size = if k >= 1 then Vector3.new(s * 1.9, 0.12, s * 1.9) else Vector3.one * (s * 1.2)
			dr.d.CFrame = CFrame.new(if k >= 1 then dr.to + UP * 0.2 else pos)
			dr.e.CFrame = CFrame.new(if k >= 1 then dr.to + UP * 0.14 else pos)
			local law = warningOpacity(dr.to)
			local flying = dr.glob ~= nil and k < 1
			dr.d.Transparency = if flying then 1 else fadeTo(splat, law)
			dr.e.Transparency = if flying then 1 else fadeTo(clamp01(0.2 + splat), law)
			alive = alive or splat < 1
		end
		stamp(st, "inkDrops", 1 - window(t, t1, t1 + 0.3))
		return alive
	end
end

-- A white-hot star flash (the brightest value on the contact), pooled StarBurst, growing then fading over `dur`.
local function whiteFlash(st, posFn, size, t0, dur, name)
	local h = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * size, cframe = CFrame.new(0, -4096, 0) })
	return function(t)
		if not h then
			return false
		end
		if t < t0 then
			hide(h)
			return true
		end
		local k = window(t, t0, t0 + dur)
		local pos = if typeof(posFn) == "function" then posFn() else posFn
		h:SetSize(Vector3.one * size * (0.55 + 0.6 * easeOut(k, 2)))
		h:PivotTo(CFrame.new(pos) * CFrame.Angles(0, t * 3, 0))
		h:SetTransparency(fadeTo(clamp01(k ^ 1.3), warningOpacity(pos)))
		stamp(st, name or "whiteFlash", size * (1 - k))
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- M1 strokes (page u across, v up; studs). The four strokes of 文: dot, horizontal, falling left, falling right.
local M1_STROKES = {
	{ path = { { -1.9, 10.4 }, { 0.2, 6.8 }, { 1.7, 2.8 } }, widths = { 1.4, 6.4, 5.0 } },
	{ path = { { -11, 6.4 }, { -5, 7.2 }, { 3, 7.6 }, { 9.5, 7.4 }, { 11.2, 5.2 } }, widths = { 4.6, 3.4, 3.2, 4.4, 2.6 } },
	{ path = { { 6, 10 }, { 4, 7.2 }, { 0, 4.2 }, { -6, 1.6 } }, widths = { 4.6, 3.8, 2.6, 0.8 } },
	{ path = { { -5, 12.6 }, { -2.75, 8.6 }, { 0, 4.7 }, { 2.5, 2.3 }, { 5.2, 1.4 } }, widths = { 1.4, 2.2, 3.1, 4.0, 0.8 } }, -- finisher: ~half the area of v1, 12.6 tall
}

-- M1 · Pendant tap. Each peck paints its stroke 10 tall (finisher 14) on the air at the footprint's centre, its ink lands
-- on the footprint (dot splash ring, horizontal wave front, falling-left spray of drops, falling-right ink nova), and the
-- stroke hangs for 4 s.
function Moves.M1(st)
	brushLayer(st)
	local beat = math.clamp(st.beat or 1, 1, 4)
	local fp = st.footprint or {}
	local centre, dir = ringCentre(fp, st.direction)
	local floor = floorBelow(centre)
	local def = M1_STROKES[beat]
	local stroke = Stroke.new({ frame = pageFrame(floor, dir, 15, 0.8), path = v2(def.path), widths = def.widths, depth = 1.1, rim = true, name = "S38M1Stroke" })
	local t0 = st.releaseAt - 0.03
	local t1 = st.releaseAt + (if st.finisher then 0.12 else 0.08)
	addLayer(st, paintLayer(st, stroke, t0, t1, 1, { name = "m1Stroke", floorY = floor.Y, headSize = if st.finisher then 2.2 else 1.6 }))
	local landT = st.contactAt
	if beat == 1 then
		addLayer(st, whiteFlash(st, stroke:World(Vector2.new(1.2, 3.4), 1.6), 10, landT - 0.02, 0.32, "dotFlash"))
		addLayer(st, groundRing(st, floor, 1.5, (fp.radius or 13.6), landT, landT + 0.34, VERMILION, 0.8))
		addLayer(st, inkWash(st, floor, dir, "disc", fp.radius or 13.6, landT, landT + 0.4, { count = 6, name = "dotSplash" }))
		addLayer(st, function(t)
			if t >= landT then
				speciesBurst(st, "InkSplash", { at = CFrame.new(floor), size = 36, lifetime = 0.6 })
				cue("InkDot", st, floor)
				return false
			end
			return true
		end)
	elseif beat == 2 then
		-- The wave front: a flat vermilion crescent with an ink hull runs from the vertex to the fan edge over the sweep.
		local front = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = VERMILION, outline = true, outlineColor = INK, size = Vector3.new(4, 0.6, 2), cframe = CFrame.new(0, -4096, 0) })
		local vertex = floorBelow(fp.origin or floor)
		local R = fp.radius or 20.4
		addLayer(st, function(t)
			if not front then
				return false
			end
			if t < landT then
				hide(front)
				return true
			end
			local k = window(t, landT, landT + 0.14)
			local fade = window(t, landT + 0.1, landT + 0.34)
			local r = 3 + (R - 3) * easeOut(k, 1.8)
			local width = 2 * r * math.sin(rad(58))
			front:SetSize(Vector3.new(width, 0.7, r * 0.42))
			front:PivotTo(CFrame.lookAt(vertex + dir * (r * 0.82) + UP * 0.5, vertex + dir * (r + 1) + UP * 0.5))
			front:SetTransparency(fadeTo(fade, warningOpacity(vertex + dir * r)))
			stamp(st, "waveFront", r * (1 - fade))
			if fade >= 1 then
				free(st, front)
				return false
			end
			return true
		end)
		addLayer(st, inkWash(st, vertex, dir, "fan", R, landT, landT + 0.36, { angle = 120, count = 6, name = "fanWash" }))
	elseif beat == 3 then
		local vertex = fp.origin or floor
		local R = fp.radius or 27.2
		local right = rightOf(dir)
		local points = {}
		local n = if st.quality == "Reduced" then 6 else 12
		for i = 1, n do
			local a = rad(-62 + (i - 1) / (n - 1) * 124)
			local r = R * (0.45 + 0.45 * hash(i * 5.3 + beat))
			table.insert(points, vertex + (dir * math.cos(a) + right * math.sin(a)) * r)
		end
		addLayer(st, inkDrops(st, function()
			return stroke:World(Vector2.new(-6, 1.6))
		end, points, st.releaseAt + 0.06, landT + 0.04))
		addLayer(st, inkWash(st, floorBelow(vertex), dir, "fan", R, landT, landT + 0.4, { angle = 140, count = 7, name = "sprayWash" }))
	else
		-- Finisher: the flared foot presses down; a white-hot press flash, an ink nova ring and a splash crown.
		local foot = stroke:World(Vector2.new(2.5, 2.3))
		addLayer(st, groundRing(st, floor, 2, fp.radius or 18.7, landT, landT + 0.42, VERMILION, 1.1))
		addLayer(st, inkWash(st, floor, dir, "disc", fp.radius or 18.7, landT, landT + 0.5, { count = 8, name = "novaWash" }))
		local flash = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * 6, cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if t < landT then
				hide(flash)
				return true
			end
			if not st.finisherFired then
				st.finisherFired = true
				speciesBurst(st, "InkSplash", { at = CFrame.new(floorBelow(foot)), size = 56, lifetime = 0.8 })
				burst(st, "Energy", "EnergyImpact", { at = CFrame.new(foot), size = 12, lifetime = 0.4, color = TINT })
				cue("InkPress", st, foot)
			end
			local k = window(t, landT, landT + 0.22)
			if flash then
				flash:SetSize(Vector3.one * (4 + 5 * easeOut(k, 2)))
				flash:PivotTo(CFrame.new(foot) * CFrame.Angles(0, t * 3, 0))
				flash:SetTransparency(fadeTo(clamp01(k ^ 1.2), warningOpacity(foot)))
			end
			stamp(st, "pressFlash", 14 * (1 - k))
			if k >= 1 then
				free(st, flash)
				return false
			end
			return true
		end)
	end
	-- The peck: neck loads back, the beak stabs through the stroke, a wing flicks on the off side.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, if st.finisher then 0.12 else 0.08, 0.2)
		local side = if beat % 2 == 0 then -1 else 1
		pose(motion, "head", rot(26, side * 12, 0), load)
		pose(motion, "head", rot(-38, -side * 16, side * 8), strike)
		pose(motion, "beak", rot(-12, 0, 0), strike)
		pose(motion, "spine", rot(-8 * strike + 4 * load, side * 6 * strike, 0), 1)
		pose(motion, if side > 0 then "wingR" else "wingL", rot(10, 0, side * 38), strike)
		pose(motion, "tail", rot(18, side * 10, 0), strike)
		if st.finisher then
			motion.rootPivot = Vector3.new(0, 0, 0)
			motion.root = CFrame.new(0, 0.8 * load, 0) * rot(10 * load - 8 * strike, 0, 0)
			pose(motion, "wingL", rot(14, 0, -48), load + strike)
			pose(motion, "wingR", rot(14, 0, 48), load + strike)
		end
	end
end

-- E strokes: a vertical banner 竖, top at the bell's mouth, foot 1.8 above the floor.
local BANNER = { path = { { 0, 40 }, { 0.3, 26 }, { -0.2, 12 }, { 0.4, 1.8 } }, widths = { 6.4, 5.0, 5.0, 6.2 } }

-- E · Three-chime peal. A bronze bell 10 across hangs 46 up over the target and is struck three times. Each chime rings an
-- upright bronze sound ring and unrolls a vertical brush stroke 40 tall from the bell's mouth to the floor (left, centre,
-- right); at each landing a white-hot foot flash, an ink splash and an ink wash run across the whole disc.
function Moves.E(st)
	brushLayer(st)
	local fp1 = partFootprint(st, 1) or st.footprint or {}
	local centre = floorBelow(fp1.origin or (st.aim or st.origin))
	local dir = st.direction
	local right = rightOf(dir)
	local R = fp1.radius or 22
	local quality = st.quality
	-- The bell: bronze tiers, a vermilion lip, a dark mouth. Fades in and drops from 62 to 46 over the wind-up.
	local folder = propParent()
	local bellParts = {}
	local BELL = {
		{ "BellCrown", Enum.PartType.Cylinder, BRONZE, Enum.Material.Metal, Vector3.new(1.6, 3.6, 3.6), CFrame.new(0, 5.4, 0) },
		{ "BellShoulder", Enum.PartType.Cylinder, BRONZE, Enum.Material.Metal, Vector3.new(3.2, 6.8, 6.8), CFrame.new(0, 3.4, 0) },
		{ "BellWaist", Enum.PartType.Cylinder, BRONZE, Enum.Material.Metal, Vector3.new(3.4, 8.4, 8.4), CFrame.new(0, 0.4, 0) },
		{ "BellLip", Enum.PartType.Cylinder, VERMILION, Enum.Material.Neon, Vector3.new(0.9, 10.4, 10.4), CFrame.new(0, -1.6, 0) },
		{ "BellMouth", Enum.PartType.Cylinder, INK, Enum.Material.SmoothPlastic, Vector3.new(0.4, 8.8, 8.8), CFrame.new(0, -2.0, 0) },
		{ "BellLoop", Enum.PartType.Block, BRONZE_LIGHT, Enum.Material.Metal, Vector3.new(1.0, 2.2, 0.6), CFrame.new(0, 7.2, 0) },
	}
	-- retrofit G03: the kit Bell (mouth pivot, crown +Y, bronze Metal) with a Neon RingTorus lip that flashes on each
	-- strike and a dark RimDisc mouth. The six parts below are the fallback when the pool refuses.
	local kitBell = mesh(st, "Bell", { material = Enum.Material.SmoothPlastic, color = BRONZE, outlineColor = INK, transparency = 1, size = Vector3.new(10, 10.2, 10) })
	local kitLip = kitBell and mesh(st, "RingTorus", { material = Enum.Material.Neon, color = VERMILION, outline = false, transparency = 1, size = Vector3.new(10.4, 1, 10.4) }) or nil
	local kitMouth = kitLip and mesh(st, "RimDisc", { material = Enum.Material.SmoothPlastic, color = INK, outline = false, transparency = 1, size = Vector3.new(8.6, 0.3, 8.6) }) or nil
	if kitBell then
		kitBell.Part.Material = Enum.Material.Metal
	end
	local useKit = kitMouth ~= nil
	for i, spec in if useKit then {} else BELL do
		local p = newPart(spec[1], spec[2], spec[3], spec[4], folder)
		p.Size = spec[5]
		table.insert(st.extra, p)
		bellParts[i] = p
	end
	local AXIS = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis (X) upright
	local strikeTimes = {}
	for i = 1, 3 do
		strikeTimes[i] = partAt(st, i) - (st.contactAt - st.releaseAt) -- the chime rings, the banner falls `travel` s
	end
	addLayer(st, function(t)
		local appear = smooth(window(t, st.windupAt, st.windupAt + 0.35))
		local drop = easeOut(window(t, st.windupAt, st.releaseAt), 2.2)
		local leave = window(t, st.tailUntil - 0.4, st.tailUntil)
		local swing = 0
		for _, s in strikeTimes do
			if t >= s then
				swing += math.sin((t - s) * 26) * math.exp(-(t - s) * 6) * 9
			end
		end
		local pos = centre + UP * (62 - 16 * drop + 10 * leave)
		local frame = CFrame.new(pos) * CFrame.Angles(0, 0, rad(swing))
		local glow = 0
		for _, s in strikeTimes do
			glow = math.max(glow, 1 - window(t, s, s + 0.25))
		end
		if useKit then
			local tr = fadeTo(1 - appear * (1 - leave), warningOpacity(pos))
			kitBell:PivotTo(frame * CFrame.new(0, -2.05, 0))
			kitBell:SetTransparency(tr)
			kitLip:PivotTo(frame * CFrame.new(0, -1.6, 0))
			kitLip.Part.Color = VERMILION:Lerp(CORE, if t >= strikeTimes[1] then glow else 0)
			kitLip:SetTransparency(tr)
			kitMouth:PivotTo(frame * CFrame.new(0, -1.85, 0))
			kitMouth:SetTransparency(tr)
		else
			local frames = {}
			for i, spec in BELL do
				frames[i] = frame * spec[6] * AXIS
			end
			Workspace:BulkMoveTo(bellParts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			bellParts[4].Color = VERMILION:Lerp(CORE, if t >= strikeTimes[1] then glow else 0)
			for _, p in bellParts do
				p.Transparency = fadeTo(1 - appear * (1 - leave), warningOpacity(p.Position))
			end
		end
		stamp(st, "bell", 10 * appear * (1 - leave))
		return t < st.tailUntil
	end)
	-- Per chime: the sound ring, the banner and the landing.
	local offsets = { -10, 0, 10 }
	for i = 1, 3 do
		local strikeT, landT = strikeTimes[i], partAt(st, i)
		local foot = floorBelow(centre + right * offsets[i])
		-- The sound ring: an upright bronze ring round the bell, tilted 20° off the view axis, expanding 6 -> 24.
		local ring = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = BRONZE, outline = true, outlineColor = INK, size = Vector3.new(12, 1, 12), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not ring then
				return false
			end
			if t < strikeT then
				hide(ring)
				return true
			end
			if not st["rang" .. i] then
				st["rang" .. i] = true
				burst(st, "Energy", "RingPulse", { at = cameraFacing(centre + UP * 46), size = 26, lifetime = 0.5, color = BRONZETINT })
				cue("Chime" .. i, st, centre + UP * 46)
			end
			local k = window(t, strikeT, strikeT + 0.45)
			local r = 6 + 18 * easeOut(k, 2)
			ring:SetSize(Vector3.new(2 * r, 1.2 * (1 - 0.6 * k), 2 * r))
			ring:PivotTo(CFrame.lookAt(centre + UP * 46, centre + UP * 46 - dir) * CFrame.Angles(rad(90), 0, 0) * CFrame.Angles(rad(20), 0, 0))
			ring:SetTransparency(fadeTo(clamp01(k ^ 1.3), warningOpacity(centre + UP * 46)))
			stamp(st, "chimeRing", r * (1 - k))
			if k >= 1 then
				free(st, ring)
				return false
			end
			return true
		end)
		-- The banner unrolls from the bell's mouth to the floor between the chime and the landing, then hangs.
		local frame = pageFrame(foot, dir, 6, 0)
		local banner = Stroke.new({ frame = frame, path = v2(BANNER.path), widths = BANNER.widths, depth = 1.6, rim = true, name = "S38Banner" })
		addLayer(st, paintLayer(st, banner, strikeT, landT, i, { name = "banner", floorY = foot.Y, ease = function(x)
			return easeIn(x, 1.6)
		end, headSize = 3 }))
		-- Landing: white-hot foot flash (brightest at contact), species splash, ink wash over the whole disc.
		local flash = mesh(st, "StarBurst", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.one * 8, cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if t < landT then
				hide(flash)
				return true
			end
			if not st["landed" .. i] then
				st["landed" .. i] = true
				speciesBurst(st, "InkSplash", { at = CFrame.new(foot - dir * 2), size = 2.6 * R, lifetime = 0.9 })
				if quality ~= "Reduced" then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(foot), size = 2 * R, lifetime = 0.8, color = TINT })
				end
				cue("BannerLand" .. i, st, foot)
			end
			banner:SetRimColor(if t < landT + 0.14 then CORE else VERMILION)
			local k = window(t, landT, landT + 0.4)
			if flash then
				flash:SetSize(Vector3.new(14, 18, 14) * (0.55 + 0.7 * easeOut(k, 2)))
				flash:PivotTo(CFrame.new(foot + UP * 3 - dir * 2.5) * CFrame.Angles(0, t * 4, 0))
				flash:SetTransparency(fadeTo(clamp01(k ^ 1.1), warningOpacity(foot)))
			end
			stamp(st, "footFlash", 12 * (1 - k))
			if k >= 1 then
				free(st, flash)
				return false
			end
			return true
		end)
		addLayer(st, inkWash(st, centre, dir, "disc", R, landT, landT + 0.6, { count = 8, name = "chimeWash" .. i }))
		addLayer(st, groundRing(st, centre, 3, R, landT, landT + 0.5, VERMILION, 1.0))
	end
	-- The crane rears, wings half open, and strikes up at the bell three times with its beak.
	st.perform = function(t, motion)
		local rear = smooth(window(t, st.windupAt, st.releaseAt)) * (1 - smooth(window(t, st.tailUntil - 0.5, st.tailUntil)))
		motion.rootPivot = Vector3.new(0, 0, 1.2)
		motion.root = CFrame.new(0, 0.6 * rear, 0) * rot(16 * rear, 0, 0)
		pose(motion, "wingL", rot(20, 0, -55), rear)
		pose(motion, "wingR", rot(20, 0, 55), rear)
		pose(motion, "tail", rot(-20, 0, 0), rear)
		pose(motion, "legL", rot(-10, 0, 0), rear)
		local strike = 0
		for _, s in strikeTimes do
			strike = math.max(strike, 1 - math.abs(t - s) / 0.12)
		end
		pose(motion, "head", rot(30 + 22 * clamp01(strike), 0, 0), rear)
		pose(motion, "beak", rot(14 * clamp01(strike), 0, 0), 1)
	end
end

-- F stroke (u along the lane 0..70, v across): press, a living S, the flick.
local F_STROKE = { path = { { 0, 0.6 }, { 8, -0.4 }, { 20, 0.9 }, { 34, -0.8 }, { 48, 0.6 }, { 60, -0.3 }, { 70, 0.8 } }, widths = { 6.6, 4.6, 4.0, 4.2, 4.6, 5.2, 1.2 } }

-- F · Silent brush. The crane glides the lane, wing tip dragging; one horizontal stroke 70 long, banked toward the camera
-- 3.5 up, follows it (the flick finishes the last third). At the cut a white cut line runs its length, the stroke parts in
-- two, and ink fins 13 tall burst up along it over an ink wash 20 wide; the halves hang on.
function Moves.F(st)
	brushLayer(st)
	local fp = st.footprint or {}
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local start = floorBelow(fp.origin or st.origin)
	local length = fp.length or 70
	local width = fp.width or 20
	local glideEnd = st.contactAt - 0.15
	local frame = ribbonFrame(start, dir, 32, 3.5)
	local stroke = Stroke.new({ frame = frame, path = v2(F_STROKE.path), widths = F_STROKE.widths, depth = 1.1, rim = true, name = "S38FStroke" })
	local glideDist = 44
	local glideShare = glideDist / 70
	addLayer(st, paintLayer(st, stroke, st.releaseAt, glideEnd + 0.08, 1, { name = "fStroke", noHang = true, floorY = start.Y, ease = function(x)
		local glide = (glideEnd - st.releaseAt) / (glideEnd + 0.08 - st.releaseAt)
		return if x < glide then glideShare * (x / glide) else glideShare + (1 - glideShare) * easeOut((x - glide) / (1 - glide), 2)
	end }))
	local cutT = st.contactAt
	-- Hold the whole stroke until the cut, then split it into two halves that part and hang.
	addLayer(st, function(t)
		if t < glideEnd + 0.08 then
			return true
		end
		if t < cutT then
			stroke:Reveal(1)
			stroke:Apply(0, true)
			return true
		end
		local halves = {}
		for h, sgn in { 1, -1 } do
			local path, widths = {}, {}
			for i, p in F_STROKE.path do
				path[i] = Vector2.new(p[1], p[2] + sgn * F_STROKE.widths[i] * 0.26)
				widths[i] = F_STROKE.widths[i] * 0.5
			end
			local half = Stroke.new({ frame = frame, path = path, widths = widths, depth = 1.1, rim = st.quality ~= "Reduced", name = "S38FHalf" })
			half:Reveal(1, true)
			half:Apply(0, true)
			halves[h] = { stroke = half, sgn = sgn }
		end
		stroke:Destroy()
		addLayer(st, function(t2)
			local k = easeOut(window(t2, cutT, cutT + 0.3), 2)
			for _, hv in halves do
				hv.stroke:SetMotion(CFrame.new(0, hv.sgn * 1.4 * k, 0) * CFrame.Angles(rad(hv.sgn * 8 * k), 0, 0))
				hv.stroke:Apply(0, true)
			end
			if k >= 1 then
				for _, hv in halves do
					hang(hv.stroke, st.castId, 1, { quality = st.quality, floorY = start.Y })
				end
				return false
			end
			return true
		end)
		return false
	end)
	-- The cut line: a white-hot slab along the stroke, flashing 0.12 s (brightest at contact).
	-- retrofit G03: the white-hot line and its glow are Neon BeamCylinders a third wider (round shading); blocks fall back
	local cutBeam = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, transparency = 1, size = Vector3.one })
	local glowBeam = cutBeam and mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = VERMILION_HOT, outline = false, transparency = 1, size = Vector3.one }) or nil
	local cut = newPart("CutLine", Enum.PartType.Block, CORE, Enum.Material.Neon, propParent())
	local cutGlow = newPart("CutGlow", Enum.PartType.Block, VERMILION_HOT, Enum.Material.Neon, propParent())
	local cutSheen = newPart("CutSheen", Enum.PartType.Block, CORE, Enum.Material.Neon, propParent())
	table.insert(st.extra, cutSheen)
	table.insert(st.extra, cut)
	table.insert(st.extra, cutGlow)
	addLayer(st, function(t)
		if t < cutT - 0.02 then
			return true
		end
		local k = window(t, cutT - 0.02, cutT + 0.4)
		local run = easeOut(window(t, cutT - 0.02, cutT + 0.04), 2)
		local len = length * run
		local mid = frame * Vector3.new(len * 0.5, 0, 0.9)
		cut.Size = Vector3.new(1.1, 1.1, math.max(0.1, len))
		cutGlow.Size = Vector3.new(2.6, 1.6, math.max(0.1, len + 2))
		cut.CFrame = CFrame.lookAt(mid, mid + dir)
		cutGlow.CFrame = cut.CFrame
		cutSheen.Size = Vector3.new(3.6, 0.3, math.max(0.1, len))
		cutSheen.CFrame = cut.CFrame * CFrame.new(0, 0.7, 0)
		local law = warningOpacity(mid)
		cut.Transparency = fadeTo(clamp01(k ^ 2), law)
		cutGlow.Transparency = fadeTo(clamp01(0.35 + k), law)
		if glowBeam then
			local a, b = mid - dir * (len * 0.5), mid + dir * (len * 0.5)
			placeBeam(cutBeam, a, b, 1.45, cut.Transparency)
			placeBeam(glowBeam, a - dir, b + dir, 3.4, cutGlow.Transparency)
			cut.Transparency, cutGlow.Transparency = 1, 1
		end
		cutSheen.Transparency = fadeTo(clamp01(0.15 + k * 1.1), law)
		stamp(st, "cutLine", len * (1 - k))
		if not st.cutFired and t >= cutT then
			st.cutFired = true
			cue("BrushCut", st, mid)
			local n = if st.quality == "Reduced" then 2 else 4
			for i = 1, n do
				local p = start + dir * (length * (i - 0.5) / n)
				speciesBurst(st, "InkSplash", { at = CFrame.new(p), size = 50, lifetime = 0.8 })
			end
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(frame * Vector3.new(length * 0.25, 0, 1)), size = 14, lifetime = 0.35, color = TINT })
		end
		return k < 1
	end)
	-- Ink fins: upright ink blades with a vermilion hull rising 13 tall along the stroke, leaning alternately.
	local fins = {}
	local nFins = if st.quality == "Reduced" then 6 else 12
	for i = 1, nFins do
		fins[i] = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = INK, outline = true, outlineColor = VERMILION, size = Vector3.new(3, 12, 1), cframe = CFrame.new(0, -4096, 0) })
	end
	-- White-hot cut edges on the tall fins ahead of the caster (the brightest value on the hero's contact).
	local cores = {}
	for i = 1, nFins do
		if length * (i - 0.5) / nFins - glideDist > 3 then
			cores[i] = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.4, 8, 0.6), cframe = CFrame.new(0, -4096, 0) })
		end
	end

	addLayer(st, function(t)
		if t < cutT then
			for _, f in fins do
				hide(f)
			end
			return true
		end
		local rise = easeOut(window(t, cutT, cutT + 0.09), 2)
		local fall = window(t, cutT + 0.25, cutT + 0.7)
		for i, f in fins do
			if f then
				local u = length * (i - 0.5) / nFins
				local base = start + dir * u + rightOf(dir) * (((i % 2) * 2 - 1) * 1.6)
				-- No opaque geometry between the follow camera and the caster: fins behind the glide's end stay low.
				local ahead = u - glideDist
				local h = (if ahead > 3 then 15 else 3.5) * rise * (1 - 0.5 * fall)
				f:SetSize(Vector3.new(4.6, math.max(0.2, h), 1.2))
				f:PivotTo(CFrame.lookAt(base, base - dir) * CFrame.Angles(0, 0, rad(((i % 2) * 2 - 1) * 18)) * CFrame.new(0, h * 0.5, 0))
				f:SetTransparency(fadeTo(clamp01(fall ^ 1.2), warningOpacity(base)))
				local c = cores[i]
				if c then
					local ch = h * 0.62
					c:SetSize(Vector3.new(1.4, math.max(0.2, ch), 0.7))
					c:PivotTo(CFrame.lookAt(base, base - dir) * CFrame.Angles(0, 0, rad(((i % 2) * 2 - 1) * 18)) * CFrame.new(0, h * 0.62, -0.4))
					c:SetTransparency(fadeTo(clamp01(fall * 1.4), warningOpacity(base)))
				end
			end
		end
		stamp(st, "inkFins", 13 * rise * (1 - fall))
		if fall >= 1 then
			for _, f in fins do
				free(st, f)
			end
			for _, c in cores do
				free(st, c)
			end
			return false
		end
		return true
	end)
	addLayer(st, inkWash(st, start, dir, "lane", length, cutT, cutT + 0.6, { width = width, count = 7, name = "laneWash" }))
	-- Silent glide: crouch, then body level and forward, neck stretched, wings spread, the right wing tip dragging.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local glide = smooth(window(t, st.releaseAt - 0.05, st.releaseAt + 0.08)) * (1 - smooth(window(t, cutT + 0.1, cutT + 0.45)))
		local crouch = load * (1 - glide)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, -0.6 * crouch + 0.9 * glide, 0) * rot(-14 * glide, 0, 0)
		pose(motion, "head", rot(-18 * glide + 12 * crouch, 0, 0), 1)
		pose(motion, "wingL", rot(6, 0, -70), glide)
		pose(motion, "wingR", rot(6, 0, 30), glide) -- the dragging tip stays low
		pose(motion, "wingL", rot(0, 0, -20), crouch)
		pose(motion, "wingR", rot(0, 0, 20), crouch)
		pose(motion, "legL", rot(-55, 0, 0), glide)
		pose(motion, "legR", rot(-55, 0, 0), glide)
		pose(motion, "tail", rot(-10, 0, 0), glide)
	end
end

-- R arcs: an upright crescent 18 tall (page u, v), mirrored for the second wing.
local R_ARC = { path = { { -2.1, 16.6 }, { 1.1, 13.2 }, { 2.6, 8.6 }, { 1.1, 3.9 }, { -2.1, 1.2 } }, widths = { 0.8, 2.3, 3.1, 2.3, 0.8 } } -- v2: ~30% smaller, 16.6 tall

-- R · Bell crossing. The crane pirouettes, wings out like a bell's skirt; each wing throws an upright brush arc 18 tall
-- that sweeps out across the fan along a diagonal, the two crossing in its middle (white-hot flash at the crossing), each
-- painting a raised trail behind it: the 乂 that hangs. Ink fronts run out over the fan. Every enemy touched is Marked.
function Moves.R(st)
	brushLayer(st)
	local fp1 = partFootprint(st, 1) or st.footprint or {}
	local vertex = floorBelow(fp1.origin or st.origin)
	local dir = unitFlat(fp1.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local radius = fp1.radius or 32
	local centre = vertex + dir * (radius * 0.55)
	local crossings = {}
	for i, sgn in { 1, -1 } do
		local a = rad(sgn * 52)
		local axis = dir * math.cos(a) + right * math.sin(a)
		local from = centre - axis * 17
		local to = centre + axis * 17
		local t0 = partAt(st, i)
		local t1 = t0 + 0.4
		-- the arc: page facing back toward the camera, sliding along the diagonal
		local path = {}
		for j, p in R_ARC.path do
			path[j] = Vector2.new(p[1] * sgn, p[2])
		end
		local arc = Stroke.new({ frame = pageFrame(from, dir, 8, 0.6), path = path, widths = R_ARC.widths, depth = 1.3, rim = true, name = "S38Arc" })
		arc:Reveal(1, true)
		arc:Apply(1, false)
		local arcFrom
		addLayer(st, function(t)
			if t < st.releaseAt - 0.05 then
				arc:Apply(1, false)
				return true
			end
			-- Thrown from the wing at release, then sweeping out along the diagonal over the part's sweep.
			local k = easeOut(window(t, t0, t1), 1.4)
			local fade = window(t, t1, t1 + 0.18)
			arcFrom = arcFrom or floorBelow(from)
			local base = arcFrom:Lerp(floorBelow(to), k)
			local grow = easeOut(window(t, st.releaseAt - 0.06, st.releaseAt + 0.02), 2)
			arc.frame = pageFrame(base, dir, 8, 0.6) * CFrame.Angles(0, rad(sgn * 18), 0)
			arc:SetMotion(CFrame.identity)
			arc:Apply(clamp01(fade + (1 - grow) * 0.8), true)
			stamp(st, "arc" .. i, 18 * grow * (1 - fade))
			if fade >= 1 then
				arc:Destroy()
				return false
			end
			return true
		end)
		table.insert(st.extra, arc.model)
		-- the trail painted behind the arc (raised, banked toward the camera)
		local tLen = 34
		local trailFrame = ribbonFrame(from, axis, 30, 2.6)
		local trail = Stroke.new({ frame = trailFrame, path = v2({ { 0, 0 }, { 6, 0.6 }, { 12, -0.3 }, { 17, 0.2 }, { 22, -0.5 }, { 28, 0.3 }, { tLen, 0 } }), widths = { 3.8, 3.0, 2.6, 2.6, 3.0, 3.4, 1.0 }, depth = 0.9, rim = true, name = "S38ArcTrail" })
		addLayer(st, paintLayer(st, trail, t0, t1, i, { name = "trail" .. i, thread = false, floorY = vertex.Y, ease = function(x)
			return easeOut(x, 1.4)
		end, headSize = 1.2 }))
		-- the ink front: a flat crescent running out from the vertex over the fan for this part's sweep
		local front = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = VERMILION, outline = true, outlineColor = INK, size = Vector3.new(4, 0.6, 2), cframe = CFrame.new(0, -4096, 0) })
		addLayer(st, function(t)
			if not front then
				return false
			end
			if t < t0 then
				hide(front)
				return true
			end
			local k = window(t, t0, t1)
			local fade = window(t, t1 - 0.05, t1 + 0.25)
			local r = 3 + (radius - 3) * k
			front:SetSize(Vector3.new(2 * r * math.sin(rad(66)), 0.7, r * 0.36))
			front:PivotTo(CFrame.lookAt(vertex + dir * (r * 0.8) + UP * (0.5 + 0.2 * i), vertex + dir * (r + 1) + UP * (0.5 + 0.2 * i)))
			front:SetTransparency(fadeTo(clamp01(fade + 0.1 * (i - 1)), warningOpacity(vertex + dir * r)))
			stamp(st, "fanFront" .. i, r * (1 - fade))
			if fade >= 1 then
				free(st, front)
				return false
			end
			return true
		end)
		crossings[i] = t0 + 0.2
	end
	-- The crossing: both arcs pass the middle; a white-hot cross glint and a bronze bell-ring stand there.
	local crossT = (crossings[1] + crossings[2]) * 0.5
	local glint = mesh(st, "CutX", { material = Enum.Material.Neon, color = CORE, outline = true, outlineColor = VERMILION, size = Vector3.new(8, 8, 1), cframe = CFrame.new(0, -4096, 0) })
	local bell = mesh(st, "RingTorus", { material = Enum.Material.Neon, color = BRONZE, outline = true, outlineColor = INK, size = Vector3.new(8, 1, 8), cframe = CFrame.new(0, -4096, 0) })
	addLayer(st, function(t)
		if t < crossT then
			hide(glint)
			hide(bell)
			return true
		end
		if not st.crossFired then
			st.crossFired = true
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 9), size = 14, lifetime = 0.35, color = TINT })
			cue("Crossing", st, centre)
		end
		local k = window(t, crossT, crossT + 0.3)
		local law = warningOpacity(centre)
		if glint then
			glint:SetSize(Vector3.new(10, 10, 1) * (0.6 + 0.8 * easeOut(k, 2)))
			glint:PivotTo(cameraFacing(centre + UP * 9) * CFrame.Angles(0, 0, rad(45)))
			glint:SetTransparency(fadeTo(clamp01(k ^ 1.2), law))
		end
		if bell then
			local r = 3 + 9 * easeOut(k, 2)
			bell:SetSize(Vector3.new(2 * r, 1, 2 * r))
			bell:PivotTo(CFrame.lookAt(centre + UP * 9, centre + UP * 9 - dir) * CFrame.Angles(rad(90), 0, 0) * CFrame.Angles(rad(24), 0, 0))
			bell:SetTransparency(fadeTo(clamp01(k ^ 1.4), law))
		end
		stamp(st, "crossing", 12 * (1 - k))
		if k >= 1 then
			free(st, glint)
			free(st, bell)
			return false
		end
		return true
	end)
	addLayer(st, inkWash(st, vertex, dir, "fan", radius, partAt(st, 1) + 0.25, partAt(st, 2) + 0.75, { angle = 140, count = 8, name = "fanWash" }))
	-- The pirouette: one full turn through release, wings out like a skirt, one leg tucked, neck up.
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt))
		local spin = smooth(window(t, st.releaseAt - 0.12, st.releaseAt + 0.42))
		local settle = smooth(window(t, st.releaseAt + 0.42, st.releaseAt + 0.8))
		local out = load * (1 - settle)
		motion.rootPivot = Vector3.new(0, 0, 0)
		motion.root = CFrame.new(0, 0.5 * out, 0) * CFrame.Angles(0, -math.pi * 2 * spin, 0)
		pose(motion, "wingL", rot(-6, 0, -78), out)
		pose(motion, "wingR", rot(-6, 0, 78), out)
		pose(motion, "head", rot(24, 0, 0), out)
		pose(motion, "legL", rot(70, 0, 0), out)
		pose(motion, "tail", rot(-25, 0, 0), out)
	end
end

-- Q: the character 本 (field plane: u right, v forward/up the tilted page). Endpoints match AbilityKits.S38 Q_STROKES.
-- Lead ruling (Q, built differently from the kit, recorded): the character stands on an UPRIGHT paper page at the far
-- side of the field, facing the camera, base on the floor, 60 tall. The follow camera (24 back, 20.6 deg down, 70 deg FOV)
-- shows a standing page at this distance only from the floor to about 27 studs under the top HUD, so the five strokes are
-- drawn at Q_CHAR_SCALE of the kit's 50 so the whole of 本 reads in the held frame. The damage stays on the field (D-XL).
local Q_PAGE_FORWARD = 58 -- studs ahead of the caster's floor point along the aim
local Q_PAGE_W, Q_PAGE_H = 76, 60
local Q_CHAR_SCALE = 0.46 -- 本's strokes 23 long (the kit's 50 x 0.46): it spans 1.5-25.5 up on the page
local Q_CHAR_U = -10 -- the character sits left of the page centre, the seal to its right
local Q_CHAR_H = 1.5 + 27 * Q_CHAR_SCALE -- page height of the character's origin (its lowest point, v = -27, sits 1.5 up)
local Q_STROKES = {
	{ path = { { -25, 14 }, { -14, 14.6 }, { 0, 15 }, { 14, 15.4 }, { 25, 15.5 } }, widths = { 7.5, 5.4, 5.0, 5.4, 7.2 } },
	{ path = { { 0, 25 }, { 0.3, 12 }, { 0, 0 }, { -0.3, -12 }, { 0, -25 } }, widths = { 7.0, 5.6, 5.2, 5.4, 3.0 } },
	{ path = { { -1, 12 }, { -7.75, 2.25 }, { -14.5, -7.5 }, { -21.25, -17.25 }, { -28, -27 } }, widths = { 6.4, 5.6, 4.6, 3.0, 0.9 } },
	{ path = { { 1, 12 }, { 7.75, 2.25 }, { 14.5, -7.5 }, { 21.25, -17.25 }, { 28, -27 } }, widths = { 2.4, 4.2, 5.8, 7.4, 1.4 } },
	{ path = { { -25, -14 }, { -12, -13.5 }, { 0, -13.3 }, { 12, -13 }, { 25, -12.5 } }, widths = { 6.6, 5.0, 4.8, 5.2, 6.8 } },
}

-- Q · Calligraphy of sound. Paper world (0-0.6 s): paper over the D-XL field, a scroll arc of paper panels with ink-wash
-- mountains, and an upright page 76 x 60 at the field's far side (58 ahead) rise in world space. The crane rises and dances
-- five strokes (1.5 s from release), painting 本 in black on the upright page. The character hangs (a vermilion target
-- frame shows where the seal will land beside it); the seal, a vermilion block 30 x 22 with a bronze crane knob, swings in
-- from above and slams face-first onto the page; every stroke detonates (Q's at the slam, the other moves' live strokes on
-- the server's Mark CastVerbs) and the character's ink print and the seal's print stay on the page through the tail.
function Moves.Q(st)
	brushLayer(st)
	local fp = st.footprint or {}
	local dir = unitFlat(fp.direction or st.direction, st.direction)
	local right = rightOf(dir)
	local C = floorBelow(fp.origin or st.origin)
	local R = fp.radius or 40
	local quality = st.quality
	local folder = propParent()
	local releaseT, contactT, tailT = st.releaseAt, st.contactAt, st.tailUntil
	local paperIn = st.windupAt + 0.6
	local paperOut0 = tailT - 0.7
	-- Paper page: tiles over the field (per-tile law 11), parchment.
	local tiles = {}
	local tile = if quality == "Reduced" then 14 else 10
	local n = math.ceil(R / tile)
	for gx = -n, n - 1 do
		for gz = -n, n - 1 do
			local cx, cz = (gx + 0.5) * tile, (gz + 0.5) * tile
			if math.sqrt(cx * cx + cz * cz) <= R - tile * 0.35 then
				local p = newPart("PaperTile", Enum.PartType.Block, if (gx + gz) % 2 == 0 then PAPER else PAPER:Lerp(PAPER_SHADE, 0.35), Enum.Material.SmoothPlastic, folder)
				p.Size = Vector3.new(tile + 0.05, 0.12, tile + 0.05)
				p.CFrame = CFrame.fromMatrix(C + right * cx + dir * cz + UP * 0.1, right, UP)
				table.insert(st.extra, p)
				table.insert(tiles, { part = p, d = math.sqrt(cx * cx + cz * cz) })
			end
		end
	end
	-- Scroll arc: paper panels 40 tall standing at R + 6 over the far side (-80..80 degrees), mountains in front.
	local panels = {}
	local arcR = R + 6
	for a = -80, 80, 20 do
		local ang = rad(a)
		local out = dir * math.cos(ang) + right * math.sin(ang)
		local p = newPart("PaperPanel", Enum.PartType.Block, PAPER_SHADE, Enum.Material.SmoothPlastic, folder)
		paperFaces(p, PAPER_SHADE)
		table.insert(st.extra, p)
		table.insert(panels, { part = p, out = out, width = 2 * arcR * math.sin(rad(10)) + 1.2, base = C + out * arcR })
	end
	local mountains = {}
	if quality ~= "Reduced" then
		for i, m in { { -55, 14 }, { -30, 22 }, { -8, 16 }, { 18, 24 }, { 44, 15 }, { 62, 19 } } do
			local ang = rad(m[1])
			local out = dir * math.cos(ang) + right * math.sin(ang)
			local w = newPart("InkMountain", Enum.PartType.Block, INK_WASH, Enum.Material.SmoothPlastic, folder)
			paperFaces(w, INK_WASH)
			table.insert(st.extra, w)
			table.insert(mountains, { part = w, base = C + out * (arcR - 1.2), out = out, h = m[2], i = i })
		end
	end
	addLayer(st, function(t)
		local inK = smooth(window(t, st.windupAt, paperIn))
		local outK = smooth(window(t, paperOut0, tailT))
		local k = inK * (1 - outK)
		for _, tl in tiles do
			-- the page unrolls outward from the centre
			local local_ = clamp01(inK * 1.6 - tl.d / R * 0.6) * (1 - outK)
			local c = tl.part.Position
			local h = tile * 0.5
			local law = math.min(warningOpacity(c), warningOpacity(c + right * h + dir * h), warningOpacity(c - right * h + dir * h),
				warningOpacity(c + right * h - dir * h), warningOpacity(c - right * h - dir * h))
			tl.part.Transparency = fadeTo(1 - local_ * 0.97, law)
		end
		local pp, pf = {}, {}
		for _, pn in panels do
			local h = 40 * smooth(window(t, st.windupAt + 0.1, paperIn + 0.1)) * (1 - outK)
			pn.part.Size = Vector3.new(pn.width, math.max(0.1, h), 0.6)
			table.insert(pp, pn.part)
			table.insert(pf, CFrame.lookAt(pn.base + UP * (h * 0.5), pn.base + UP * (h * 0.5) - pn.out) * CFrame.Angles(rad(-4), 0, 0))
			pn.part.Transparency = fadeTo(1 - k * 0.95, warningOpacity(pn.base))
		end
		for _, m in mountains do
			local h = m.h * smooth(window(t, st.windupAt + 0.25 + m.i * 0.03, paperIn + 0.25)) * (1 - outK)
			m.part.Size = Vector3.new(m.h * 0.9, m.h * 0.9, 0.4)
			table.insert(pp, m.part)
			table.insert(pf, CFrame.lookAt(m.base, m.base - m.out) * CFrame.new(0, h - m.h * 0.64, 0) * CFrame.Angles(0, 0, rad(45)))
			m.part.Transparency = fadeTo(1 - k * 0.45, warningOpacity(m.base))
		end
		if #pp > 0 then
			Workspace:BulkMoveTo(pp, pf, Enum.BulkMoveMode.FireCFrameChanged)
		end
		stamp(st, "paperWorld", k)
		return t < tailT
	end)
	addLayer(st, function(t)
		if t >= st.windupAt + 0.1 and not st.driftFired then
			st.driftFired = true
			speciesBurst(st, "PaperDrift", { at = CFrame.new(C + dir * 8), size = 34, count = 4, spread = R * 0.8, loopFor = math.max(0.5, tailT - (st.windupAt + 0.1) - 0.5) })
			cue("PaperFade", st, C)
		end
		return not st.driftFired
	end)
	-- The upright page: parchment 76 x 60 standing at the field's far side, facing the camera, with a dark roller at its foot.
	local casterFloor = floorBelow(st.origin or C)
	local pageBase = floorBelow(casterFloor + dir * Q_PAGE_FORWARD)
	local pageFrame = CFrame.fromMatrix(pageBase, right, UP) -- X across, Y up, Z toward the camera
	local page = newPart("S38QPage", Enum.PartType.Block, PAPER, Enum.Material.SmoothPlastic, folder)
	paperFaces(page, PAPER, { Enum.NormalId.Front, Enum.NormalId.Back })
	local roller = kitOrPart(st, "bar", "S38QPageRoller", Enum.PartType.Cylinder, INK_WASH, Enum.Material.SmoothPlastic, folder, { axis = "X" })
	table.insert(st.extra, page)
	table.insert(st.extra, roller)
	addLayer(st, function(t)
		local rise = smooth(window(t, st.windupAt + 0.05, paperIn + 0.15)) * (1 - smooth(window(t, paperOut0, tailT)))
		local h = math.max(0.1, Q_PAGE_H * rise)
		page.Size = Vector3.new(Q_PAGE_W, h, 0.5)
		page.CFrame = pageFrame * CFrame.new(0, h * 0.5, -0.4)
		roller.Size = Vector3.new(Q_PAGE_W + 3, 1.6, 1.6)
		roller.CFrame = pageFrame * CFrame.new(0, 0.8, 0.2)
		local law = warningOpacity(pageBase)
		page.Transparency = fadeTo(1 - rise * 0.98, law)
		roller.Transparency = fadeTo(1 - rise, law)
		stamp(st, "qPage", h)
		return t < tailT
	end)
	-- The character, stroke by stroke from release, 0.27 s each with 0.03 s between, on the page.
	local plane = pageFrame * CFrame.new(Q_CHAR_U, Q_CHAR_H, 0.6)
	st.qPlane = plane
	st.qStrokes = {}
	for i, def in Q_STROKES do
		local qpath, qwidths = {}, {}
		for j, p in def.path do
			qpath[j] = Vector2.new(p[1] * Q_CHAR_SCALE, p[2] * Q_CHAR_SCALE)
			qwidths[j] = def.widths[j] * Q_CHAR_SCALE * 1.25
		end
		local stroke = Stroke.new({ frame = plane, path = qpath, widths = qwidths, depth = 1.2, rim = true, name = "S38QStroke" })
		local t0 = releaseT + (i - 1) * 0.3
		addLayer(st, paintLayer(st, stroke, t0, t0 + 0.27, 1, { name = "qStroke" .. i, floorY = pageBase.Y, headSize = 1.8 }))
		addLayer(st, function(t)
			if t >= t0 and not st["qFlash" .. i] then
				st["qFlash" .. i] = true
				burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(stroke:World(stroke.path[1])), size = 9, lifetime = 0.3, color = TINT })
				cue("QStroke" .. i, st, stroke:World(stroke.path[1]))
			end
			return not st["qFlash" .. i]
		end)
		st.qStrokes[i] = stroke
	end
	-- Target square during the hold: a thin vermilion frame on the page where the seal lands.
	local SEAL_W, SEAL_H = 30, 22
	-- The seal stamps the page beside the character on its right (where a calligrapher stamps), fully in frame.
	local SEAL_AT = CFrame.new(Q_CHAR_U + 34, 12.5, 0.6)
	local target = {}
	for i = 1, 4 do
		local p = kitOrPart(st, "bar", "SealTarget", Enum.PartType.Block, VERMILION, Enum.Material.Neon, folder, { axis = "X" })
		table.insert(st.extra, p)
		target[i] = p
	end
	local holdT = releaseT + 1.5
	addLayer(st, function(t)
		local k = smooth(window(t, holdT, holdT + 0.15)) * (1 - window(t, contactT, contactT + 0.05))
		local g = 1.25 - 0.25 * smooth(window(t, holdT, contactT))
		local sw, sh = SEAL_W * g, SEAL_H * g
		local sides = {
			{ CFrame.new(0, sh * 0.5, 0.3), sw }, { CFrame.new(0, -sh * 0.5, 0.3), sw },
			{ CFrame.new(sw * 0.5, 0, 0.3) * CFrame.Angles(0, 0, math.pi / 2), sh }, { CFrame.new(-sw * 0.5, 0, 0.3) * CFrame.Angles(0, 0, math.pi / 2), sh },
		}
		for i, p in target do
			p.Size = Vector3.new(sides[i][2] + 0.8, 0.8, 0.3)
			p.CFrame = pageFrame * SEAL_AT * sides[i][1]
			p.Transparency = fadeTo(1 - k * (0.6 + 0.4 * math.abs(math.sin(t * 12))), warningOpacity(p.Position))
		end
		stamp(st, "sealTarget", k)
		return t < contactT + 0.1
	end)
	-- The seal, beside the character on the page's right: a squat vermilion block 30 x 30 x 14 with a white-hot carved face, a
	-- slender bronze handle and crane knob (49 along the page normal, ~54 up at the slam); it rests on its print 0.5 s.
	local normal = pageFrame.ZVector
	local sealParts = {}
	local SEAL = {
		{ "SealBody", Enum.PartType.Block, SEAL_RED, Enum.Material.SmoothPlastic, Vector3.new(SEAL_W, SEAL_H, 10), CFrame.new(0, 0, 5.6) },
		{ "SealBand", Enum.PartType.Block, VERMILION, Enum.Material.Neon, Vector3.new(SEAL_W + 1.2, SEAL_H + 1.2, 1.6), CFrame.new(0, 0, 3.6) },
		{ "SealFace", Enum.PartType.Block, VERMILION, Enum.Material.Neon, Vector3.new(SEAL_W + 0.6, SEAL_H + 0.6, 1.0), CFrame.new(0, 0, 0.5) },
		{ "SealCarveH", Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(SEAL_W * 0.72, 2.0, 1.1), CFrame.new(0, 3.5, 0.45) },
		{ "SealCarveV", Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(2.0, SEAL_H * 0.72, 1.1), CFrame.new(-4, 0, 0.45) },
		{ "SealCarveB", Enum.PartType.Block, CORE, Enum.Material.Neon, Vector3.new(SEAL_W * 0.5, 2.0, 1.1), CFrame.new(3, -5.5, 0.45) },
		{ "SealKnobNeck", Enum.PartType.Block, BRONZE, Enum.Material.Metal, Vector3.new(6, 6, 5), CFrame.new(0, 0, 13) },
		{ "SealKnobHead", Enum.PartType.Block, BRONZE_LIGHT, Enum.Material.Metal, Vector3.new(7, 8, 3), CFrame.new(0, 2, 16.5) },
		{ "SealKnobCrest", Enum.PartType.Block, VERMILION, Enum.Material.Neon, Vector3.new(2.6, 2.6, 1.4), CFrame.new(0, 4.6, 18.2) },
	}
	local SEAL_KIT = { SealBand = "pane", SealFace = "pane", SealCarveH = "bar", SealCarveV = "bar", SealCarveB = "bar", SealKnobCrest = "pane" }
	for i, spec in SEAL do
		local kind = SEAL_KIT[spec[1]]
		local p = if kind then kitOrPart(st, kind, spec[1], spec[2], spec[3], spec[4], folder) else newPart(spec[1], spec[2], spec[3], spec[4], folder)
		p.Size = spec[5]
		if spec[4] ~= Enum.Material.Neon then
			paperFaces(p, spec[3]) -- the seal's stone body and bronze knob (mesh-requests: block with the Paper texture)
		end
		table.insert(st.extra, p)
		sealParts[i] = p
	end
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = INK
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	local sealModel = Instance.new("Model")
	sealModel.Name = "S38Seal"
	sealModel.Parent = folder
	for _, p in sealParts do
		p.Parent = sealModel
	end
	hl.Parent = sealModel
	table.insert(st.extra, sealModel)
	local appearT = holdT
	addLayer(st, function(t)
		if t < appearT then
			for _, p in sealParts do
				p.Transparency = 1
			end
			return true
		end
		-- hangs high over the page and turns (hold), swings in and slams face-first onto the page in 0.25 s (ease in), rests
		-- on its print 0.5 s, then pulls back 8 and fades
		local hoverY = 40 - 6 * smooth(window(t, appearT, st.releaseAt + 1.85))
		local fall = easeIn(window(t, contactT - 0.25, contactT), 2.6)
		local back = easeOut(window(t, contactT + 0.5, contactT + 1.0), 2) * 8
		local y = if t < contactT then hoverY * (1 - fall) else 0
		local z = if t < contactT then 14 * (1 - fall) else back
		local tilt = if t < contactT then 40 * (1 - fall) else 0
		local spin = (1 - fall) * (1 - window(t, appearT, contactT)) * 30
		local squash = 1 - 0.08 * (1 - window(t, contactT, contactT + 0.12))
		local frame = pageFrame * SEAL_AT * CFrame.new(0, y, z) * CFrame.Angles(rad(-tilt), 0, rad(spin))
		local frames = {}
		for i, spec in SEAL do
			local cf = spec[6]
			frames[i] = frame * CFrame.new(cf.X, cf.Y, cf.Z * (if t >= contactT then squash else 1))
		end
		kitBulkMove(sealParts, frames)
		local alpha = 1 - smooth(window(t, appearT, appearT + 0.2))
		alpha = math.max(alpha, window(t, contactT + 0.9, contactT + 1.2))
		local hot = 1 - window(t, contactT, contactT + 0.2)
		for i, p in sealParts do
			p.Transparency = fadeTo(alpha, warningOpacity(p.Position))
			if SEAL[i][1] == "SealFace" or SEAL[i][1] == "SealBand" then
				p.Color = VERMILION:Lerp(CORE, if t >= contactT then hot else 0)
			end
		end
		hl.OutlineTransparency = math.max(0.1, alpha)
		stamp(st, "seal", (1 - alpha) * 30)
		return t < contactT + 1.25
	end)
	-- Impact: a white-hot square flash on the page, the SealSlam bake (ink and vermilion shock over the field), the
	-- shared shock ring and starburst; the print stays. Detonations come from the server's Mark CastVerbs (fallback: Q's
	-- own strokes burst locally if no verb arrived within 0.25 s).
	local flash = kitOrPart(st, "pane", "SealFlash", Enum.PartType.Block, CORE, Enum.Material.Neon, folder)
	local sealPrint = kitOrPart(st, "pane", "SealPrint", Enum.PartType.Block, VERMILION, Enum.Material.Neon, folder)
	local printCarve = {}
	for i = 1, 3 do
		printCarve[i] = kitOrPart(st, "pane", "SealPrintCarve", Enum.PartType.Block, PAPER, Enum.Material.SmoothPlastic, folder)
		table.insert(st.extra, printCarve[i])
	end
	table.insert(st.extra, flash)
	table.insert(st.extra, sealPrint)
	addLayer(st, function(t)
		if t < contactT then
			return true
		end
		if not st.slamFired then
			st.slamFired = true
			cue("SealSlam", st, C)
			local at = (pageFrame * SEAL_AT).Position
			speciesBurst(st, "SealSlam", { at = CFrame.new(floorBelow(at) + normal * 2), size = 90, lifetime = 1.6 }) -- at the seal's foot
			burst(st, "Energy", "Starburst", { at = cameraFacing(at + normal * 2), size = 34, lifetime = 0.45, color = TINT })
			if quality ~= "Reduced" then
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(C), size = 2 * R, lifetime = 0.9, color = TINT })
				burst(st, "Impact", "DustSkirt", { at = CFrame.new(C), size = 2 * R, lifetime = 1.0, color = PAPERTINT })
			end
		end
		local k = window(t, contactT, contactT + 0.16)
		flash.Size = Vector3.new(SEAL_W * (1.1 + 0.5 * k), SEAL_H * (1.1 + 0.5 * k), 0.6)
		flash.CFrame = pageFrame * SEAL_AT * CFrame.new(0, 0, 1.4)
		flash.Transparency = fadeTo(clamp01(k ^ 1.4), warningOpacity(flash.Position))
		local p = smooth(window(t, contactT + 0.05, contactT + 0.2)) * (1 - window(t, tailT - 0.5, tailT))
		sealPrint.Size = Vector3.new(SEAL_W, SEAL_H, 0.4)
		sealPrint.CFrame = pageFrame * SEAL_AT * CFrame.new(0, 0, 0.2)
		sealPrint.Transparency = fadeTo(1 - p, warningOpacity(sealPrint.Position))
		local carves = { { 0, 3.5, SEAL_W * 0.72, 2.0 }, { -4, 0, 2.0, SEAL_H * 0.72 }, { 3, -5.5, SEAL_W * 0.5, 2.0 } }
		for i, c in carves do
			printCarve[i].Size = Vector3.new(c[3], c[4], 0.42)
			printCarve[i].CFrame = pageFrame * SEAL_AT * CFrame.new(c[1], c[2], 0.3)
			printCarve[i].Transparency = sealPrint.Transparency
		end
		stamp(st, "sealPrint", p)
		stamp(st, "sealFlash", 1 - k)
		if t >= contactT + 0.1 and not st.qPrint then
			-- The stamp soaks the character into the page: a flat ink print of 本 stays on the page through the tail while the
			-- painted strokes burst off it.
			st.qPrint = {}
			for _, def in Q_STROKES do
				local path, widths = {}, {}
				for j, p in def.path do
					path[j] = Vector2.new(p[1] * Q_CHAR_SCALE, p[2] * Q_CHAR_SCALE)
					widths[j] = def.widths[j] * Q_CHAR_SCALE * 1.25
				end
				local pr = Stroke.new({ frame = plane * CFrame.new(0, 0, -0.45), path = path, widths = widths, depth = 0.2, rim = quality ~= "Reduced", name = "S38QPrint", parent = folder })
				pr:Reveal(1, true)
				pr:Apply(0, true)
				table.insert(st.qPrint, pr)
				table.insert(st.extra, pr)
			end
		end
		if st.qPrint then
			local fadeK = window(t, tailT - 0.6, tailT)
			for _, pr in st.qPrint do
				pr:Apply(fadeK, true)
			end
			stamp(st, "qPrint", 1 - fadeK)
		end
		if t >= contactT + 0.02 and not st.qFallback then
			st.qFallback = true
			for _, entry in hanging do
				if entry.castId == st.castId and not entry.burstAt then
					burstEntry(entry, st.castId, false)
				end
			end
		end
		return t < tailT
	end)
	-- The dance: the crane rises 3 studs on beating wings and the neck sweeps after each stroke; at the hold the wings
	-- lift high; at the slam it crouches and spreads.
	st.perform = function(t, motion)
		local rise = smooth(window(t, st.windupAt + 0.3, releaseT)) * (1 - smooth(window(t, contactT, contactT + 0.5)))
		local dance = window(t, releaseT, holdT)
		local stroke = math.clamp(math.floor(dance * 5) + 1, 1, 5)
		local beat = math.sin(t * 16) * (1 - window(t, holdT, holdT + 0.1)) * rise
		motion.rootPivot = Vector3.new(0, 0, 0)
		local sweepYaw = ({ 30, 0, 24, -24, 30 })[stroke] * math.sin(dance * 5 * math.pi)
		motion.root = CFrame.new(0, 3 * rise, 0) * rot(-6 * rise, sweepYaw * 0.3 * rise, 0)
		pose(motion, "wingL", rot(10, 0, -50 - 24 * beat), rise)
		pose(motion, "wingR", rot(10, 0, 50 + 24 * beat), rise)
		pose(motion, "head", rot(-20 + 10 * math.sin(dance * 31), sweepYaw, 0), rise * (1 - window(t, holdT, holdT + 0.15)))
		local hold = smooth(window(t, holdT, holdT + 0.15)) * (1 - smooth(window(t, contactT, contactT + 0.2)))
		pose(motion, "wingL", rot(30, 0, -80), hold)
		pose(motion, "wingR", rot(30, 0, 80), hold)
		pose(motion, "head", rot(35, 0, 0), hold)
		local slam = smooth(window(t, contactT, contactT + 0.1)) * (1 - smooth(window(t, contactT + 0.4, tailT)))
		pose(motion, "wingL", rot(-10, 0, -60), slam)
		pose(motion, "wingR", rot(-10, 0, 60), slam)
		pose(motion, "legL", rot(-40, 0, 0), rise)
		pose(motion, "legR", rot(-40, 0, 0), rise)
		pose(motion, "tail", rot(20, 0, 0), rise)
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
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
	knownIds[payload.castId] = true
	task.delay(30, function()
		knownIds[payload.castId] = nil
	end)
	local st = newState(payload)
	casts[st.castId] = st
	qualityOf(st)
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S38] " .. tostring(err))
		end
	end
end

local function onVerb(payload)
	if payload.verb ~= "Mark" or type(payload.targets) ~= "table" then
		return
	end
	for _, target in payload.targets do
		if target.enemyId == nil and target.ground and target.echo ~= nil then
			if target.phase == "apply" then
				if knownIds[payload.castId] then
					inkPlanted(payload, target)
				end
			elseif target.phase == "detonate" then
				inkDetonated(payload, target)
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
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
	elseif kind == "CastResolved" then
		st.resolved = true
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local recent = {}
S38.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S38.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for i = #hanging, 1, -1 do
			hanging[i].stroke:Destroy()
			for _, gy in hanging[i].geysers or {} do
				gy.body:Destroy()
				gy.edge:Destroy()
				gy.core:Destroy()
			end
			table.remove(hanging, i)
		end
		table.clear(byEcho)
		table.clear(pendingPlants)
		return
	end
	stats.frames += 1
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					noteError(err)
				end
			end
		end
	end
	for rig in S38.rigsPosed do
		if not petMotions[rig.model] then
			pcall(applyRig, rig, nil)
			if next(rig.touched) == nil then
				S38.rigsPosed[rig] = nil
			end
		end
	end
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S38.Stats.poseMicros += us
		S38.Stats.poseFrames += 1
		S38.Stats.poseMaxMicros = math.max(S38.Stats.poseMaxMicros, us)
		if not ok then
			noteError(err)
		end
	end
	-- Casts end on the cast clock: a Director.Freeze hold (gate tool) keeps them alive.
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
		if st.soft then
			local ok, err = pcall(Soft.Flush, st.soft, st.t)
			if not ok then
				noteError(err)
			end
		end
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	updateInk()
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S38.Start()
	if started then
		return
	end
	started = true
	S38.connections = {}
	RunService:BindToRenderStep("S38SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) or #hanging > 0 then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			noteError(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or S38.stopped then
			return
		end
		S38.connections[#S38.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is off
	-- when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "EnergyImpact" }, { "Energy", "RingPulse" }, { "Energy", "Starburst" }, { "Energy", "MuzzleFlare" },
			{ "Impact", "DustSkirt" }, { "Impact", "ShockRingGround" } }
		if Species then
			for _, effect in { "InkSplash", "StrokeBurst", "SealSlam", "PaperDrift" } do
				if Species[effect] then
					table.insert(list, { LIB, effect })
				end
			end
		end
		task.spawn(function()
			pcall(Flip.Preload, list)
		end)
	end
end

function S38.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality, flipBudget = budget,
			flips = #st.flips, extra = #st.extra })
	end
	return { stats = stats, live = live, hanging = #hanging, species = Species ~= nil }
end

-- The hanging strokes: count, echoes and expiry per entry (Studio check of the hook).
function S38.Ink()
	local now = inkNow()
	local out = {}
	for _, e in hanging do
		table.insert(out, { castId = e.castId, part = e.part, echoes = e.echoCount, planted = e.planted, ttl = math.floor((e.expiresAt - now) * 100) / 100,
			bursting = e.burstAt ~= nil, length = math.floor(e.stroke.length * 10) / 10, parts = #e.stroke.parts })
	end
	local pending = 0
	for _ in pendingPlants do
		pending += 1
	end
	return { now = now, entries = out, pending = pending, plants = stats.plants, detonations = stats.detonations, generic = stats.generic }
end

-- Studio capture helper: wait for the next S38 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the Cast
-- Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function S38.WaitFreeze(slot, field, offset, kind, timeout)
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
		S38.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S38.Thaw()
	S38.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, hanging strokes) and require a fresh clone.
function S38.Stop()
	S38.stopped = true
	RunService:UnbindFromRenderStep("S38SpeciesLayers")
	for _, c in S38.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for i = #hanging, 1, -1 do
		hanging[i].stroke:Destroy()
		table.remove(hanging, i)
	end
end

function S38.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S38.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S38StudioBridge")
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

function S38.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe with explicit options (at = CFrame or Vector3).
function S38.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	if typeof(opts.at) == "Vector3" then
		opts.at = CFrame.new(opts.at)
	end
	opts.castId = opts.castId or "s38probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Burst, library or LIB, effect or "InkSplash", opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio bench: re-pose cost of n S38 atlas bodies with a full cast pose.
function S38.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local template = ReplicatedStorage:FindFirstChild("ChimecrestRig")
		local m = if template then template:Clone() else Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = Vector3.zero, root = CFrame.new(0, 1, 0) * rot(-8, 20, 0) }
			pose(motion, "head", rot(-20, 15, 5), 1)
			pose(motion, "beak", rot(-10, 0, 0), 1)
			pose(motion, "spine", rot(5, -10, 0), 1)
			pose(motion, "wingL", rot(10, 0, -60), 1)
			pose(motion, "wingR", rot(10, 0, 60), 1)
			pose(motion, "legL", rot(-40, 0, 0), 1)
			pose(motion, "legR", rot(-40, 0, 0), 1)
			pose(motion, "tail", rot(20, 10, 0), 1)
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

S38.Moves = Moves
S38.Stroke = Stroke

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S38StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S38StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S38[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S38.Start()

return S38
