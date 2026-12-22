--!nonstrict
-- L17 Sunbastion species layers for the pet ability overhaul (Phase 4 batch 6, claude-ability-l17-1203).
--
-- Kit: Shared.Pets.AbilityKits.L17 (roster-4 "L17 Sunbastion": siege engineer, Tier 3, Heavy). This module draws what
-- is specific to the species on top of the Cast Director's shared spectacle stack: walls of hard-light brick
-- (VfxMeshPool BrickWall battlements in sandstone ochre with burnt-umber outline shells, a hard-light gold rim and
-- glowing white-gold mortar lines, banner-red banners). M1 shoves arcs of battlements forward and its finisher leaves
-- one standing; E raises a box of four walls 24 tall round the caster and lets it fall open outward; F charges behind a
-- tower shield of light while a zigzag rampart rises and collapses sideways behind it; R slams two gate doors 22 tall
-- shut across the fan; Q raises a citadel round the field ahead (four towers 55 tall, curtain walls, banners, locked
-- gates) and folds it inward wall by wall, the towers falling onto the centre last.
-- Hook: abilityKit.hook.siege (server op "siege"): the M1 finisher's battlement and R's closed gates are planted walls
-- that stand 6 s (drawn by a module-level wall registry that outlives the planting cast); a later move whose footprint
-- meets a wall knocks it over (the registry draws the fall on the server's fall lane at the knocking part's time).
-- Plain parts come from a small own pool, the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact
-- bakes plus the species bakes in Shared.Vfx.L17SunbastionNiagara, registered as AbilityLibrary.Sunbastion), and the
-- pet performance re-poses the AtlasPetRig rhino.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L17 draws only hand-side light there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L17". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from F01 (batch 5, S50/L08 lineage, K3 law 11 fix).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Planted walls live on server time in the wall registry (their own pseudo cast "L17Walls"), law 11 every frame.
-- Ownership in motion: the horn glow and the tower shield follow the caster every frame; battlements, the box, the
-- rampart, the gates, the citadel and planted walls stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L17.Debug(), L17.WaitFreeze(...), L17.FreezeAt(...), L17.Thaw(), L17.LayerLog(), L17.Bench(n, frames),
-- L17.Stats (poseMicros / poseFrames / poseMaxMicros), L17.Walls() (the wall registry).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L17 = {}

local KIT_ID = "L17"
local LIB = "Sunbastion" -- species Niagara library (L17SunbastionNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

-- ── Species data (batch 6 template: palette, tints, Niagara systems and the channel map are in the head part) ──
-- Kit palette: core white-gold mortar light, saturated burnt sienna (dark on the floor, J8), dark burnt umber, complement
-- banner red. SAND is the brick body (SmoothPlastic so the BrickWall courses shade), GLOW the hard-light gold rim.
local MORTAR = Color3.fromRGB(255, 238, 190) -- kit core: white-gold mortar light (cores, mortar lines, impact edges)
local SIENNA = Color3.fromRGB(122, 48, 26) -- kit saturated: burnt sienna
local UMBER = Color3.fromRGB(74, 42, 24) -- kit dark: burnt umber outline shells, dust haze, scorch (not near-black)
local RED = Color3.fromRGB(196, 36, 40) -- kit complement: banner red (banners, pennants, gate bands)
local SAND = Color3.fromRGB(192, 138, 78) -- sandstone ochre: the brick bodies (rework r1: 214,160,74 read lemon yellow in the sun; 176,112,54 read orange)
local GLOW = Color3.fromRGB(232, 132, 48) -- hard-light amber gold (r1: was 255,196,92, read lemon): the rim copy behind each wall, merlon light, the shield frame
local RED_HOT = Color3.fromRGB(255, 70, 60) -- pennant tips and the gate seam's red edge
local SCORCH = Color3.fromRGB(92, 54, 30)
local WHITE_HOT = Color3.fromRGB(255, 249, 232) -- r1: white-hot edge lines on far heroes (Reduced has no bloom)
local MORTAR_SHADOW = Color3.fromRGB(70, 40, 22) -- r1: burnt-umber mortar shadow under each glowing mortar line -- floor marks (palette dark family, never a bright disc)
local FLAME = SAND -- own()'s default part colour (no white parts by default)
local TINT = { emissive = GLOW, core = MORTAR, dark = UMBER }
local TINT_RED = { emissive = RED, core = MORTAR, dark = UMBER }
local TINT_FLOOR = { emissive = SIENNA, core = SAND, dark = UMBER }
local SPECIES_EFFECTS = { "HornSpark", "BrickDust", "SunfoilFlare", "WallRise", "GateSlam", "CitadelRise", "TowerCrash" } -- L17 take t01
-- ── Cast performance: the AtlasPetRig rhino (white rhinoceros, recipe "rhino") ─────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (a leg swings forward),
-- positive yaw turns it left, positive roll lifts its right side. motion.root re-poses the whole body about rootPivot.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", earL = "EarL", earR = "EarR", tail = "Tail",
	hornL = "HornL", hornR = "HornR",
	foreL = "ForeL", foreR = "ForeR", hindL = "HindL", hindR = "HindR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L17.CHANNEL = CHANNEL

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
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L17SunbastionNiagara), registered as AbilityLibrary.Sunbastion
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L17SunbastionNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
			Species = entries
		end
	end
end


local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L17.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L17/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L17.SetAudioHook(fn)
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

local function qualityOf(st)
	if player and player:GetAttribute("ReducedEffects") == true then
		st.quality = "Reduced"
		return "Reduced"
	end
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

-- Horizontal unit vector from a point toward the camera (used to cull the near arc in the camera cone).
local function towardCamera(from)
	local camera = Workspace.CurrentCamera
	if not camera then
		return Vector3.zAxis
	end
	return unitFlat(camera.CFrame.Position - from, Vector3.zAxis)
end

-- ── Per-layer stage log: first visible, peak and last visible, cast-clock seconds after windupAt ──────────────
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
		row = { first = rel, peak = rel, last = rel, peakAmount = amount }
		log.layers[name] = row
	else
		row.last = rel
		if amount > row.peakAmount then
			row.peakAmount, row.peak = amount, rel
		end
	end
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = st.castId
	opts.quality = st.quality
	-- The pool's real-time expiry is only a leak guard (120 s, past any gate hold sequence); casts end on the cast clock.
	opts.lifetime = opts.lifetime or 120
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

-- ── Niagara flipbooks ────────────────────────────────────────────────────────────────────────────
local function burst(st, library, effect, opts)
	if not Flip then
		return nil
	end
	opts.castId = st.castId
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
	if h and opts.loopFor then
		table.insert(st.flips, h)
	end
	return h
end

-- A species bake from the species library (L17SunbastionNiagara). No shared stand-in: a layer without its sheet is left out.
local function sburst(st, effect, opts)
	if Species and Species[effect] then
		return burst(st, LIB, effect, opts)
	end
	return nil
end

local beamHolder
local function attachment(st, position)
	if not beamHolder or not beamHolder.Parent then
		beamHolder = Instance.new("Part")
		beamHolder.Name = "L17BeamAnchors"
		beamHolder.Anchored, beamHolder.CanCollide, beamHolder.CanQuery, beamHolder.CanTouch = true, false, false, false
		beamHolder.Transparency, beamHolder.CastShadow = 1, false
		beamHolder.Size = Vector3.one * 0.2
		beamHolder.CFrame = CFrame.identity
		beamHolder.Parent = Workspace
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = position or Vector3.zero
	a.Parent = beamHolder
	st.attachments = st.attachments or {}
	table.insert(st.attachments, a)
	return a
end

local function beam(st, library, effect, a0, a1, opts)
	if not Flip then
		return nil
	end
	opts.castId = st.castId
	opts.quality = st.quality
	opts.speciesId = KIT_ID
	opts.color = opts.color or TINT
	local ok, h = pcall(Flip.Beam, library, effect, a0, a1, opts)
	if not ok then
		stats.errors += 1
		stats.lastError = tostring(h)
		return nil
	end
	if h then
		table.insert(st.flips, h)
	end
	return h
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- ── Own cast geometry (ash piles, embers, the egg, the bird's body): pooled plain parts ─────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("L17Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L17Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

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
		outline = if brick and outline then true else false, outlineColor = outline,
	})
	if not ok or not h then
		return nil
	end
	if (not brick and material ~= Enum.Material.Neon) or (brick and material ~= Enum.Material.SmoothPlastic and material ~= Enum.Material.Plastic) then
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

kitPrewarm()

local ownFree = { Block = {}, Cylinder = {}, Ball = {} }
local OWN_CAP = { Full = 100, Reduced = 45 }

local function newOwn(shape)
	local list = ownFree[shape]
	local p = list and table.remove(list)
	if p and p.Parent then
		return p
	end
	p = Instance.new("Part")
	p.Shape = if shape == "Studs" then Enum.PartType.Block else Enum.PartType[shape]
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p:SetAttribute("L17Shape", shape)
	if shape == "Studs" then
		-- The F4 StudTile texture (2-stud pitch); it ignores Part.Transparency, so it follows the part's fade.
		local texs = {}
		for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
			local tx = Instance.new("Texture")
			tx.Texture = "rbxassetid://87617840836162"
			tx.Face = face
			tx.StudsPerTileU, tx.StudsPerTileV = 8, 8
			tx.Parent = p
			table.insert(texs, tx)
		end
		p:GetPropertyChangedSignal("Transparency"):Connect(function()
			for _, tx in texs do
				tx.Transparency = p.Transparency
			end
		end)
		p:GetPropertyChangedSignal("Color"):Connect(function()
			for _, tx in texs do
				tx.Color3 = p.Color
			end
		end)
	end
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local function releaseOwn(p)
	if not p then
		return
	end
	if typeof(p) ~= "Instance" then
		p:Release() -- a pooled kit stand-in (G06 retrofit)
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L17Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size, kit?, thin?): a part for this cast, released at End. With `kit` (G06 retrofit)
-- it is a pooled kit mesh stand-in (one pool id per cast); a plain part if the pool refuses. With kit = "studs" it is
-- a fresh block carrying the F4 StudTile texture (never returned to ownFree).
local function own(st, shape, color, material, size, kitName, thin)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kitName and kitName ~= "studs" then
		st.kitPool = st.kitPool or (tostring(st.castId) .. "#kit")
		local kp = kitPart({ name = "L17Kit", shape = Enum.PartType[shape], size = size or Vector3.one, color = color or FLAME,
			material = material or Enum.Material.SmoothPlastic, kit = kitName, thin = thin }, st.kitPool, UMBER)
		if kp then
			kp.Transparency = 1
			st.ownCount += 1
			table.insert(st.own, kp)
			return kp
		end
	end
	local p = newOwn(if kitName == "studs" then "Studs" else shape)
	p.Color = color or FLAME
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Size = size or Vector3.one
	p.Transparency = 1
	p.CFrame = PARK
	st.ownCount += 1
	table.insert(st.own, p)
	return p
end

-- A coin: a gold cylinder 4 across (axis along local X), face pressed with a pale rim.
-- ── Law 11: inside a live enemy warning, species parts keep 35% opacity ─────────────────────────────────────────
-- S13's per-part pass (batch 1) with S30's probe-plan test (batch 2, G16): every frame, after the elements have posed
-- this cast, each pooled mesh and own part whose bottom is below floor + LAW11_LOW keeps at most the warning opacity,
-- tested at its column (cast floor + 0.5 and + 3) and its four plan corners, and by plan containment exactly as the
-- gate's burial probe tests it. The element sets the unfaded value each frame; a part it left alone gets it back first.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" })
local liveWarnings = {} -- refreshed once per frame, before the law 11 pass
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

local function warningOpacity(position, anyHeight)
	if Ground and Ground.WarningFactor then
		local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
		if ok and type(k) == "number" then
			return k
		end
	end
	return 1
end

-- Plan containment exactly as the gate's burial probe tests it (WarningShape, WarningOrigin, WarningDirection,
-- WarningLength, WarningWidth, WarningRadius, WarningInner).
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
	-- L17 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- L17 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
		for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z),
			Vector3.new(0, sz.Y, 0), Vector3.new(0, -sz.Y, 0), Vector3.new(0, sz.Y * 0.5, 0), Vector3.new(0, -sz.Y * 0.5, 0) } do
			f = math.min(f, law11Factor(cf * c, floorY))
			if f < 1 then
				break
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
	-- Legacy-29 p1 (11 Dec): a G06 stand-in (KitPart) answers CFrame/Size with its logical box, but the pooled mesh
	-- drawn for it is re-axed (kitLong); test the drawn MeshPart, as the gate's burial probe does (b56 FAMILY-NOTES 6).
	local probe = part
	if typeof(part) ~= "Instance" then
		local h = rawget(part, "_h")
		if h and h.Part then
			probe = h.Part
		end
	end
	local f = if part.Transparency < 1 then partFactor(probe, floorY) else 1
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

local function law11Pass(st)
	local floorY = st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, part in st.own do
		law11Part(part, floorY)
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

-- The emitting point: the pet's CastOrigin (on its back, between the wing roots) or the avatar's casting hand (the same
-- point as PetController.GetSocket(userId, "Hand")).
local function sourcePoint(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local socket = findAttachment(model, "CastOrigin")
		if socket then
			return socket.WorldPosition
		end
		return model and model.PrimaryPart and model.PrimaryPart.Position or nil
	end
	local _, hand = avatarParts(st.userId)
	if hand then
		return (hand.CFrame * CFrame.new(0, -hand.Size.Y * 0.40, 0)).Position
	end
	return nil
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

-- ── Cast performance: the AtlasPetRig junglefowl ─────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group (a leg swings forward); positive yaw turns it left; positive roll lifts a right wing's tip (negative
-- lifts the left's). motion.hidden = true hides the body for that frame (burned to ash, inside the Q firebird).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
-- (CHANNEL and L17.CHANNEL are in the head part.)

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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), [group] = CFrame }
local function applyPose(model, motion)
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
		local m = motion[g.name]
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

local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Channel-keyed pose: pose(motion, "foreR", rot(...), w).
local function pose(motion, channel, cf, w)
	local group = CHANNEL[channel]
	if group then
		poseAdd(motion, group, cf, w)
	end
end

local function lift(motion, dy, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, dy * math.min(w, 1.5), 0)
	end
end

-- A whole-body turn (yaw, degrees, about the model's vertical through its pivot) or rear (pitch, degrees).
local function turnBody(motion, pitch, yaw, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(rot(pitch, yaw, 0), math.min(w, 1.5))
	end
end

-- A lunge of the whole body along its own forward axis (studs; -Z is forward).
local function lunge(motion, dz, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, 0, -dz * math.min(w, 1.5))
	end
end

-- Brace: the forelegs splay and plant (roll outward, a little pitch), the ears flatten. Kept under the template's name
-- `spread(motion, reach, splay, w)` (the Bench entry calls it).
local function spread(motion, reach, splay, w)
	pose(motion, "foreR", rot(reach, 0, -splay * 0.5), w)
	pose(motion, "foreL", rot(reach, 0, splay * 0.5), w)
	pose(motion, "earR", rot(-25, 0, -18), w)
	pose(motion, "earL", rot(-25, 0, 18), w)
end

-- Crouch: the hind legs load, the spine dips at the shoulders, the tail drops; the body sinks `dy` studs.
local function crouch(motion, w, dy)
	pose(motion, "hindL", rot(-18, 0, 0), w)
	pose(motion, "hindR", rot(-18, 0, 0), w)
	pose(motion, "spine", rot(-6, 0, 0), w)
	pose(motion, "tail", rot(-12, 0, 0), w)
	lift(motion, -(dy or 0.6), w)
end

-- A horn thrust: the head drops (horn level) on the load, then hooks up and to `side` on the strike.
local function hornThrust(motion, side, load, strike)
	pose(motion, "head", rot(-22, side * 6, 0), load)
	pose(motion, "head", rot(30, side * 22, side * 12), strike)
	pose(motion, "jaw", rot(-12, 0, 0), strike)
	pose(motion, "spine", rot(-5, side * 4, 0), load)
	pose(motion, "spine", rot(3, -side * 8, 0), strike)
	lunge(motion, 1.4, strike)
	pose(motion, "hindL", rot(-22, 0, 0), strike)
	pose(motion, "hindR", rot(-22, 0, 0), strike)
	pose(motion, "foreL", rot(-10, 0, 6), load)
	pose(motion, "foreR", rot(-10, 0, -6), load)
	pose(motion, "tail", rot(25, -side * 15, 0), strike)
end

-- A stamp of one forefoot (side 1 right, -1 left): lifted on `up`, driven down on `down`.
local function stamp1(motion, side, up, down)
	local leg = if side > 0 then "foreR" else "foreL"
	pose(motion, leg, rot(45, 0, 0), up * (1 - down))
	pose(motion, leg, rot(-12, 0, -side * 6), down)
	pose(motion, "spine", rot(4, 0, side * 3), up * (1 - down))
	lift(motion, -0.25, down)
end

-- A rear and bellow: the front rises (root pitch), the head throws up, the jaw opens.
local function bellow(motion, w, open)
	turnBody(motion, 14, 0, w)
	lift(motion, 0.5, w)
	pose(motion, "foreR", rot(30, 0, 0), w)
	pose(motion, "foreL", rot(30, 0, 0), w)
	pose(motion, "head", rot(30, 0, 0), w)
	pose(motion, "jaw", rot(-34, 0, 0), open or w)
	pose(motion, "earL", rot(-30, 0, 25), w)
	pose(motion, "earR", rot(-30, 0, -25), w)
	pose(motion, "tail", rot(30, 0, 0), w)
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
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		own = {},
		ownCount = 0,
		flips = {},
		layers = {},
		quality = "Full",
		pulses = {},
		hitCounts = {},
		resolved = false,
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local fp = kit.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (typeof(payload.origin) == "Vector3" and payload.origin) or Vector3.zero
	st.floorY = origin.Y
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
	for _, p in st.own do
		law11Own[p] = nil
		releaseOwn(p)
	end
	table.clear(st.own)
	for _, inst in st.extra or {} do
		inst:Destroy()
	end
	st.extra = nil
	casts[st.castId] = nil
end

-- Part times: absolute server times of each MULTI part (kit.parts), falling back to contactAt + footprint part offsets.
local function partAt(st, i)
	local p = st.parts[i]
	if type(p) == "table" and type(p.at) == "number" then
		return p.at
	end
	local fp = st.footprint
	local fpPart = fp and fp.parts and fp.parts[i]
	return st.contactAt + ((fpPart and fpPart.at) or 0)
end

local function sweepOf(st)
	local fp = st.footprint or {}
	local p1 = st.parts[1]
	local sweep = (type(p1) == "table" and p1.sweep) or fp.sweep
	return if type(sweep) == "table" and type(sweep.duration) == "number" then sweep.duration else 0
end

local function frameOf(st)
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = st.direction
	return origin, dir, rightOf(dir)
end

-- ── Shared visual pieces ─────────────────────────────────────────────────────────────────────────
-- Siege (abilityKit.hook.siege from the server op): live walls, the walls this cast knocks (with the server's fall
-- lane) and the wall this cast plants. Read once at acceptance.
local function siegeOf(st)
	local hook = st.kit and st.kit.hook
	local s = type(hook) == "table" and hook.siege or nil
	if type(s) ~= "table" then
		return nil
	end
	return s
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

local function hash2(a, b)
	return hash(a * 7.31 + b * 3.17)
end

-- Unit vector from `pos` toward the camera (3D), or `fallback`.
local function toCamera(pos, fallback)
	local camera = Workspace.CurrentCamera
	if camera then
		local d = camera.CFrame.Position - pos
		if d.Magnitude > 1e-3 then
			return d.Unit
		end
	end
	return fallback or Vector3.zAxis
end

-- True when a point sits inside the camera cone near the camera: opaque art there would stand between the camera and
-- the caster (S13's R rule) or fill the view.
local function nearCamera(pos, dist, cone)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local d = flat(pos - camera.CFrame.Position)
	if d.Magnitude < (dist or 10) then
		return true
	end
	if cone then
		local look = unitFlat(camera.CFrame.LookVector, Vector3.zAxis)
		return d.Magnitude < cone and d.Unit:Dot(look) > math.cos(rad(30))
	end
	return false
end

-- ── Claw triplet: three parallel cuts (VfxMeshPool ClawCut3, XY plane facing -Z) ────────────────────────────────
-- Layers, back to front: an oxblood Glass haze (law 5: a deep palette haze behind energy, never a black stroke), the
-- hot crimson edge (Neon, a little larger, behind), the claw-silver body (Neon) and a cold white core (Neon, in front,
-- a little smaller): read as "a silver line with a red edge" with the white-hot value on the cut itself.
local CLAW = Vector3.new(0.76711, 1, 0.02595)
local NEON = Enum.Material.Neon

-- ── Hard-light brick walls ─────────────────────────────────────────────────────────────────────────
-- One wall = the BrickWall battlement mesh (three staggered courses and three studded merlons, facing -Z, pivot at the
-- floor centre) in sandstone ochre SmoothPlastic with its burnt-umber outline hull (the brick world's dark outline,
-- law 9), a hard-light gold Neon copy a little larger just behind it (the lit rim), two white-gold Neon mortar strips
-- across the face at the course lines and, for banner styles, a banner-red banner hanging from the merlons.
-- setWall(w, base, L, H, alpha, glow, fall): base = CFrame at the floor centre, LookVector = the face; fall = radians
-- about the base line, positive toward the face. glow 0..1 lights the rim and mortar.
local WALL_MAX_SEG = 15 -- studs: one BrickWall per segment of a long wall (its three courses keep brick proportions)

local function wallDepth(L)
	return math.clamp(L * 0.17, 1.4, 3.2)
end

local function newWall(st, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local w = { banner = opts.banner, band = opts.band, mortarK = opts.mortarK or 1 }
	w.body = mesh(st, "BrickWall", { material = Enum.Material.SmoothPlastic, color = opts.color or SAND, outline = true,
		outlineColor = UMBER, size = Vector3.one, cframe = PARK })
	if not reduced or opts.rim then
		w.rim = mesh(st, "BrickWall", { material = NEON, color = GLOW, outline = false, size = Vector3.one, cframe = PARK })
	end
	w.mortar = {}
	w.shadow = {}
	for i = 1, (opts.mortarN or (if reduced then 1 else 2)) do
		-- r1: a burnt-umber mortar shadow course under each thin white-gold mortar line (the dark value layer)
		w.shadow[i] = if opts.noShadow then nil else own(st, "Block", MORTAR_SHADOW, Enum.Material.SmoothPlastic, Vector3.one, "BeamCylinder")
		w.mortar[i] = own(st, "Block", MORTAR, NEON, Vector3.one, "BeamCylinder")
	end
	if opts.banner then
		w.flag = own(st, "Block", RED, Enum.Material.SmoothPlastic, Vector3.one, "GlassPane", "Z")
		w.flagTip = if not reduced then own(st, "Block", RED_HOT, NEON, Vector3.one, "GlassPane", "Z") else nil
	end
	if opts.band then
		w.bandPart = own(st, "Block", RED, Enum.Material.SmoothPlastic, Vector3.one, "GlassPane", "Z")
	end
	if opts.cap then
		w.cap = own(st, "Block", WHITE_HOT, NEON, Vector3.one, "BeamCylinder") -- r1: a white-hot parapet line under the merlons (far walls)
	end
	return w
end

local function parkWall(w)
	if not w then
		return
	end
	for _, h in { w.body, w.rim } do
		if h then
			h:SetTransparency(1)
			h:PivotTo(PARK)
		end
	end
	for _, p in { w.mortar[1], w.mortar[2], w.shadow[1], w.shadow[2], w.flag, w.flagTip, w.bandPart, w.cap } do
		if p then
			p.Transparency = 1
			p.CFrame = PARK
		end
	end
end

local function setWall(w, base, L, H, alpha, glow, fall)
	if not w then
		return
	end
	if alpha <= 0.003 or H < 0.2 or L < 0.2 then
		parkWall(w)
		return
	end
	glow = glow or 0.4
	local cf = base * CFrame.Angles(-(fall or 0), 0, 0)
	local T = wallDepth(L)
	if w.body then
		w.body:SetSize(Vector3.new(L, H, T))
		w.body:PivotTo(cf)
		w.body:SetTransparency(1 - alpha)
	end
	if w.rim then
		w.rim:SetSize(Vector3.new(L * 1.04 + 0.35, H * 1.03 + 0.3, T * 0.8))
		w.rim:PivotTo(cf * CFrame.new(0, -0.15, T * 0.3))
		w.rim:SetTransparency(1 - alpha * (0.15 + 0.55 * glow)) -- r1: a thinner amber rim (the lemon read)
	end
	local face = -T * 0.5 - 0.07
	for i, m in w.mortar do
		local y = H * (if i == 1 then 0.3 else 0.55)
		local sh = w.shadow[i]
		if sh then
			sh.Size = Vector3.new(L * 0.97, math.max(0.35, H * 0.055) * math.sqrt(w.mortarK), 0.12)
			sh.CFrame = cf * CFrame.new(0, y, face + 0.02)
			sh.Transparency = 1 - alpha
		end
		if m then
			m.Size = Vector3.new(L * 0.9, math.max(0.14, H * 0.014) * w.mortarK, 0.14) -- mortarK: thicker on far walls (Q)
			m.CFrame = cf * CFrame.new(0, y, face - 0.04)
			m.Transparency = 1 - alpha * (0.25 + 0.75 * glow)
		end
	end
	if w.flag then
		local fw, fh = math.max(1.2, L * 0.18), H * 0.42
		w.flag.Size = Vector3.new(fw, fh, 0.16)
		w.flag.CFrame = cf * CFrame.new(0, H * 0.86 - fh * 0.5, face - 0.1)
		w.flag.Transparency = 1 - alpha
		if w.flagTip then
			w.flagTip.Size = Vector3.new(fw * 0.7, math.max(0.3, fh * 0.08), 0.2)
			w.flagTip.CFrame = cf * CFrame.new(0, H * 0.86 - fh + 0.2, face - 0.15)
			w.flagTip.Transparency = 1 - alpha * 0.9
		end
	end
	if w.cap then
		w.cap.Size = Vector3.new(L * 0.96, math.max(0.3, H * 0.035), 0.2)
		w.cap.CFrame = cf * CFrame.new(0, H * 0.74, face - 0.05)
		w.cap.Transparency = 1 - alpha * (0.4 + 0.6 * glow)
	end
	if w.bandPart then
		w.bandPart.Size = Vector3.new(L * 0.96, math.max(0.5, H * 0.09), 0.18)
		w.bandPart.CFrame = cf * CFrame.new(0, H * 0.42, face - 0.08)
		w.bandPart.Transparency = 1 - alpha
	end
end

-- Base frame for a wall from its floor centre, its along-axis and the side its face looks toward.
local function wallBase(centre, axis, faceToward)
	local normal = Vector3.new(-axis.Z, 0, axis.X)
	if faceToward and normal:Dot(flat(faceToward - centre)) < 0 then
		normal = -normal
	end
	return CFrame.lookAlong(centre, normal)
end

-- A point light parented to a pooled own part, destroyed with the cast.
local function castLight(st, color, range)
	local p = own(st, "Ball", color, Enum.Material.SmoothPlastic, Vector3.one * 0.2)
	if not p then
		return nil
	end
	p.Transparency = 1
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 30
	light.Brightness = 0
	light.Shadows = false
	light.Parent = p
	st.extra = st.extra or {}
	table.insert(st.extra, light)
	return { part = p, light = light }
end

local function moveLight(l, pos, brightness)
	if l then
		l.part.CFrame = CFrame.new(pos)
		l.light.Brightness = brightness
	end
end

-- Niagara layers: species bakes (Sunbastion) and the shared Impact library.
local function brickDust(st, pos, size, life)
	return sburst(st, "BrickDust", { at = cameraFacing(pos), size = size, lifetime = life or 1.2, passes = { "dark" }, color = TINT })
end

local function hornSpark(st, pos, size, life, tint)
	return sburst(st, "HornSpark", { at = cameraFacing(pos), size = size, lifetime = life or 0.5, color = tint or TINT })
end

local function skid(st, pos, size, life)
	return burst(st, "Impact", "DustSkirt", { at = CFrame.new(pos + UP * 0.3), size = size, lifetime = life or 0.6, color = TINT_FLOOR })
end

-- A scorch strip on the floor (palette dark, never a bright disc) with an optional thin gold line in it.
-- Returns set(a, b, width, alpha, glow).
local function newScorch(st, withLine)
	local slab = own(st, "Block", SCORCH, Enum.Material.SmoothPlastic, Vector3.one)
	local line = if withLine ~= false then own(st, "Block", GLOW, NEON, Vector3.one) else nil
	return function(a, b, width, alpha, glow)
		local d = flat(b - a)
		local len = d.Magnitude
		if alpha <= 0.003 or len < 0.1 then
			if slab then
				slab.Transparency = 1
			end
			if line then
				line.Transparency = 1
			end
			return
		end
		local cf = CFrame.lookAlong((a + b) * 0.5 + UP * 0.1, d.Unit)
		if slab then
			slab.Size = Vector3.new(width, 0.16, len)
			slab.CFrame = cf
			slab.Transparency = 1 - 0.85 * alpha
		end
		if line then
			local g = glow or 0
			line.Size = Vector3.new(width * (0.12 + 0.2 * g), 0.2, len * 0.94)
			line.CFrame = cf * CFrame.new(0, 0.03, 0)
			line.Transparency = 1 - alpha * (0.3 + 0.6 * g)
		end
	end
end

-- A flat umber ring on the floor (RingTorus, alpha blended): the drawn edge, never a bright disc.
local function floorRing(st, center, r0, r1, t0, t1)
	local h = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = UMBER, outline = false, transparency = 0.35,
		size = Vector3.new(1, 0.104, 1) * 2 * r0, cframe = PARK })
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
		stamp(st, "floorRing", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.6 * (1 - 0.5 * k), 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.2))
		h:SetTransparency(0.3 + 0.7 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
end

-- The horn (pet: the posed Emitter group on the head, else CastOrigin) or the avatar's casting hand.
local function hornPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local rig = model and rigOf(model)
		local g = rig and rig.byName[CHANNEL.emitter]
		if g and g.pivot then
			return g.pivot.Position
		end
	end
	return sourcePoint(st)
end

-- ── The wall registry: planted walls outlive their cast (6 s) ────────────────────────────────────────
-- Entries come from the planting cast's hook.siege.plant (drawn from the move's hand-off time) and are named by the
-- server ids the next cast's hook.siege.walls lists; a knocking cast's hook.siege.knocks sets the fall (the server's
-- fall lane direction) at the knocking part's time. Drawn on server time by a pseudo cast state, law 11 every frame.
local wallSt = nil
local walls = {}

local function wallState()
	if not wallSt then
		wallSt = { castId = KIT_ID .. "Walls", kit = {}, meshes = {}, own = {}, ownCount = 0, flips = {}, layers = {},
			quality = "Full", floorY = 0, pulses = {}, hitCounts = {} }
	end
	return wallSt
end

local function dropSegments(e)
	local ws = wallSt
	if not ws or not e.segs then
		return
	end
	for _, w in e.segs do
		parkWall(w)
		for _, h in { w.body, w.rim } do
			free(ws, h)
		end
		for _, p in { w.mortar[1], w.mortar[2], w.shadow[1], w.shadow[2], w.flag, w.flagTip, w.bandPart } do
			if p then
				local i = table.find(ws.own, p)
				if i then
					table.remove(ws.own, i)
					ws.ownCount -= 1
				end
				law11Own[p] = nil
				releaseOwn(p)
			end
		end
	end
	e.segs = nil
end

-- Register this cast's planted wall (geometry from the server's plant line).
local function plantWall(st, plant, style, from)
	local a, b = vec(plant.a), vec(plant.b)
	if not a or not b then
		return nil
	end
	local lifetime = (st.kit and st.kit.hook and st.kit.hook.siege and st.kit.hook.siege.lifetime) or 6
	local part = plant.part or 1
	local e = { a = a, b = b, height = plant.height or 14, from = from or (partAt(st, part) + 0.2),
		untilAt = partAt(st, part) + lifetime, style = style or "battlement", faceToward = st.origin or a, owner = st.castId }
	table.insert(walls, e)
	return e
end

local function closeTo(e, a, b)
	return (e.a - a).Magnitude < 2.5 and (e.b - b).Magnitude < 2.5
end

-- Name registry walls by the server's ids and set the knocks this cast will make.
local function readWalls(st, siege)
	for _, wv in siege.walls or {} do
		local a, b = vec(wv.a), vec(wv.b)
		if a and b and wv.id then
			local found = nil
			for _, e in walls do
				if e.id == wv.id or (not e.id and closeTo(e, a, b)) then
					found = e
					break
				end
			end
			if not found then
				found = { a = a, b = b, height = wv.height or 14, from = serverNow(), style = "battlement", faceToward = st.origin or a }
				table.insert(walls, found)
			end
			found.id = wv.id
			if type(wv.expiresAt) == "number" then
				found.untilAt = wv.expiresAt
			end
		end
	end
	for _, k in siege.knocks or {} do
		for _, e in walls do
			if e.id == k.id and not e.knockAt then
				local fp = k.footprint or {}
				e.knockAt = partAt(st, k.part or 1)
				e.fallDir = vec(fp.direction)
				e.knockQuality = st.quality
				break
			end
		end
	end
end

local function stepWalls(now)
	if #walls == 0 then
		return
	end
	local ws = wallState()
	ws.t = now
	for i = #walls, 1, -1 do
		local e = walls[i]
		local dead = (e.untilAt and now > e.untilAt) or (e.knockAt and now > e.knockAt + 1.1)
		if dead then
			dropSegments(e)
			table.remove(walls, i)
			continue
		end
		if now < e.from then
			continue
		end
		local axisV = flat(e.b - e.a)
		local L = axisV.Magnitude
		if L < 0.5 then
			continue
		end
		local axis = axisV.Unit
		local n = math.max(1, math.ceil(L / WALL_MAX_SEG))
		local segL = L / n
		if not e.segs then
			e.segs = {}
			for j = 1, n do
				e.segs[j] = newWall(ws, { banner = e.style == "battlement" and j % 2 == 1, band = e.style == "gate", rim = true })
			end
		end
		local centre = (e.a + e.b) * 0.5
		ws.floorY = math.min(e.a.Y, e.b.Y) -- law 11 tests from the wall's own floor
		local base0 = wallBase(centre, axis, e.faceToward)
		local fall, alpha, glow, H = 0, 1, 0.35 + 0.12 * math.sin(now * 4 + i), e.height
		if e.knockAt and now >= e.knockAt then
			local f = window(now, e.knockAt, e.knockAt + 0.38)
			local sign = 1
			if e.fallDir and base0.LookVector:Dot(e.fallDir) < 0 then
				sign = -1
			end
			fall = sign * rad(88) * f * f
			glow = 0.4 + 0.6 * (1 - f)
			alpha = 1 - window(now, e.knockAt + 0.55, e.knockAt + 1.05)
			if f >= 1 and not e.landed then
				e.landed = true
				local dir = (e.fallDir and unitFlat(e.fallDir)) or base0.LookVector
				local landLine = centre + dir * (e.height * 0.6)
				brickDust(ws, landLine + UP * 3, math.max(24, L * 1.1), 1.2)
				hornSpark(ws, landLine + UP * 1.5, math.max(18, L * 0.8), 0.5)
				skid(ws, landLine, math.max(20, L), 0.7)
				cue("WallTopple", ws, landLine)
			end
		elseif e.untilAt and now > e.untilAt - 0.6 then
			local k = window(now, e.untilAt - 0.6, e.untilAt)
			H = e.height * (1 - 0.8 * k) -- sinks back into the floor
			alpha = 1 - k
		end
		for j, w in e.segs do
			local off = (j - 0.5) * segL - L * 0.5
			local base = base0 * CFrame.new(-off, 0, 0) -- lookAlong's right is the wall axis (sign irrelevant: symmetric)
			setWall(w, base, segL * 0.98, H, alpha, glow, fall)
		end
	end
	law11Pass(ws)
end

function L17.Walls()
	local out = {}
	for _, e in walls do
		table.insert(out, { id = e.id, a = e.a, b = e.b, height = e.height, from = e.from, untilAt = e.untilAt, knockAt = e.knockAt,
			style = e.style, drawn = e.segs ~= nil })
	end
	return out
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Phase weights for a swing: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- Pet-body visibility: the rig's parts get LocalTransparencyModifier = 1 while a performance asks for `hidden`
-- (PetController rewrites the root's modifier each frame, so it is re-applied every frame; restored on show).
local hiddenModels = {} -- model -> true while a performance hides it
local function setHidden(model, hidden)
	local rig = rigOf(model)
	if not rig then
		hiddenModels[model] = nil
		return
	end
	if hidden then
		for _, part in rig.parts do
			part.LocalTransparencyModifier = 1
		end
		rig.hidden = true
		hiddenModels[model] = true
	elseif rig.hidden then
		rig.hidden = false
		hiddenModels[model] = nil
		for _, part in rig.parts do
			if part.Parent then
				part.LocalTransparencyModifier = 0
			end
		end
	else
		hiddenModels[model] = nil
	end
end

-- After the frame's performances: hide what asked to be hidden, show what no longer does.
local function applyHidden(petMotions)
	for model, motion in petMotions do
		if motion.hidden then
			setHidden(model, true)
		end
	end
	for model in hiddenModels do
		local m = petMotions[model]
		if not (m and m.hidden) or not model.Parent then
			setHidden(model, false)
		end
	end
end

-- ── Skinned plan rig (rebuilt L17: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	tail = { { "TailBase", 0.6 } },
	foreL = { { "FrontL", 1 }, { "FrontLowerL", -0.35 } },
	foreR = { { "FrontR", 1 }, { "FrontLowerR", -0.35 } },
	hindL = { { "HindL", 1 }, { "HindLowerL", -0.35 } },
	hindR = { { "HindR", 1 }, { "HindLowerR", -0.35 } },
}
local BONE_GAIN = 0.8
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
	local species = model:GetAttribute("SpeciesId") or "L17"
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
	L17.BoneRig = rig -- Studio check: L17.BoneRig.map / .swap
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
-- b06-1210 l17fold (11 Dec, after cloud group 8's L15 fold): keep the feet on the floor under a cast pose. The
-- performances drop and pitch the body (E's stamp: body follow lift -0.55; Q's slam -0.65; F's charge -0.2 with the
-- forelegs thrown forward), and the legs hang rigidly from Body, so a forefoot toe went 0.88 under CampusFloor at the
-- E stamp (cloud-9 FINDING, idle -0.02). After the pose, a foot below the floor plane (the model pivot, which
-- PetController holds on the ground) folds its leg: the upper bone turns by a, the lower bone by -2a and the foot by +a
-- (the three-nailed foot stays level), with a solved by bisection until the toe rests on the floor. Forelegs fold the
-- elbow back behind the thick forearm, hind legs fold the stifle forward and the hock back, so the rhino settles into
-- a crouch. Bones PetController skipped get their pre-fold Transform back before the next pose, so a fold never
-- compounds. FrontFootL/R are the forefoot toe; HindPawL/R sit at the hock, so the hind toe tip is the profile's rest
-- offset foot.hind C -> F carried in the paw's rest frame (scaled by the rig's rest hock height).
local PLANT_LEGS = {
	{ "FrontL", "FrontLowerL", "FrontPawL", "FrontFootL" },
	{ "FrontR", "FrontLowerR", "FrontPawR", "FrontFootR" },
	{ "HindL", "HindLowerL", "HindPawL", hind = true },
	{ "HindR", "HindLowerR", "HindPawR", hind = true },
}
local PLANT_EPS, PLANT_MAX = 0.02, math.rad(70)
local HIND_C, HIND_F = Vector3.new(-0.918, 1.756, 4.463), Vector3.new(-0.918, 0.107, 3.828) -- L17 profile foot.hind (rest)
local function turnWorld(bone, axis, angle)
	local localAxis = bone.TransformedWorldCFrame:VectorToObjectSpace(axis)
	bone.Transform = bone.Transform * CFrame.fromAxisAngle(localAxis, angle)
end
local function unfold(rig)
	if not rig.folds then
		return
	end
	for bone, f in rig.folds do
		if sameFrame(bone.Transform, f.wrote) then
			bone.Transform = f.pre
		end
	end
	rig.folds = nil
end
-- the hind toe tip in each HindPaw bone's own frame (rest), once per rig
local function hindTips(model, rig)
	if rig.hindTip then
		return rig.hindTip
	end
	local species = model:GetAttribute("SpeciesId") or "L17"
	local hind = BodyPlanPose.Has(species) and BodyPlanPose.Get(species)
	hind = hind and hind.foot and hind.foot.hind
	local c = hind and hind.C and Vector3.new(hind.C[1], hind.C[2], hind.C[3]) or HIND_C
	local f = hind and hind.F and Vector3.new(hind.F[1], hind.F[2], hind.F[3]) or HIND_F
	local pivotInv = model:GetPivot():Inverse()
	rig.hindTip = {}
	for _, n in { "HindPawL", "HindPawR" } do
		local paw = rig.bones[n]
		if paw then
			local rest = pivotInv * restWorld(paw)
			local scale = if c.Y > 1e-3 then math.max(rest.Position.Y, 0) / c.Y else 1
			rig.hindTip[paw] = rest:VectorToObjectSpace((f - c) * scale)
		end
	end
	return rig.hindTip
end
local function plantFeet(model, rig)
	local bones = rig.bones
	local head, tail = bones.Head, bones.TailBase or bones.Body
	if not (head and tail) then
		return
	end
	local floorY = model:GetPivot().Position.Y
	local fwd = head.TransformedWorldCFrame.Position - tail.TransformedWorldCFrame.Position
	fwd = Vector3.new(fwd.X, 0, fwd.Z)
	if fwd.Magnitude < 1e-3 then
		return
	end
	fwd = fwd.Unit
	local axis = fwd:Cross(UP).Unit
	local tips = hindTips(model, rig)
	for _, names in PLANT_LEGS do
		local up, lo, paw = bones[names[1]], bones[names[2]], bones[names[3]]
		local tipOf
		if names.hind then
			local off = paw and tips[paw]
			tipOf = off and function()
				return paw.TransformedWorldCFrame:PointToWorldSpace(off).Y
			end
		else
			local foot = bones[names[4]]
			tipOf = foot and function()
				return foot.TransformedWorldCFrame.Position.Y
			end
		end
		if up and lo and paw and tipOf and tipOf() < floorY - PLANT_EPS then
			local pre = { [up] = up.Transform, [lo] = lo.Transform, [paw] = paw.Transform }
			local function set(a)
				up.Transform, lo.Transform, paw.Transform = pre[up], pre[lo], pre[paw]
				if a ~= 0 then
					turnWorld(up, axis, a)
					turnWorld(lo, axis, -2 * a)
					turnWorld(paw, axis, a)
				end
			end
			-- forelegs: the elbow (forearm origin) moves toward the tail; hind legs: the stifle moves toward the head
			local e0 = lo.TransformedWorldCFrame.Position
			set(0.2)
			local toHead = (lo.TransformedWorldCFrame.Position - e0):Dot(fwd) > 0
			local sign = if toHead == (names.hind == true) then 1 else -1
			local loA, hiA = 0, PLANT_MAX
			for _ = 1, 12 do
				local mid = (loA + hiA) / 2
				set(sign * mid)
				if tipOf() < floorY then
					loA = mid
				else
					hiA = mid
				end
			end
			set(sign * hiA)
			rig.folds = rig.folds or {}
			for bone, cf in pre do
				rig.folds[bone] = { pre = cf, wrote = bone.Transform }
			end
		end
	end
end
local poseBonesOnly = applyBonePose
applyBonePose = function(model, motion)
	local rig = boneRigOf(model)
	if rig then
		unfold(rig)
	end
	poseBonesOnly(model, motion)
	if rig then
		plantFeet(model, rig)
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


-- M1 · Horn brace. Each beat raises an arc of battlement segments from the floor 8 studs ahead and shoves it out across
-- the fan with the server's sweep (the wall stands on the sweep front, law 10); beats 1 and 2 crumble back into the
-- floor, the finisher's middle three straighten into the planted wall (hand-off to the wall registry).
local function arcFront(st, opts)
	local origin, dir = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 27
	local span = rad((fp.angle or 140) * 0.45) -- half the arc the segments cover (0.9 of the fan)
	local n = if st.quality == "Reduced" then math.max(3, opts.n - 1) else opts.n
	local at = (type(st.parts[1]) == "table" and st.parts[1].at) or st.contactAt
	local dur = math.max(0.08, sweepOf(st))
	local r0, r1 = 8, opts.reach or radius * 0.9
	local H = opts.height
	local rise0 = st.releaseAt - 0.1
	local yaw0 = math.atan2(dir.X, dir.Z)
	local segs = {}
	for i = 1, n do
		local a = yaw0 - span + (i - 0.5) / n * 2 * span
		segs[i] = {
			radial = Vector3.new(math.sin(a), 0, math.cos(a)),
			wall = newWall(st, { banner = opts.banner and i % 2 == 1 }),
			scorch = if st.quality ~= "Reduced" then newScorch(st, false) else nil,
			keep = opts.keep and math.abs(i - (n + 1) / 2) <= 1.01,
		}
	end
	local light = castLight(st, GLOW, 26)
	local handoff = if opts.keep then at + dur + 0.1 else nil
	st.wallHandoff = handoff
	local fired, ended = false, false
	addLayer(st, function(t)
		if t < rise0 then
			stamp(st, "hornLoad", window(t, st.windupAt, rise0))
			return true
		end
		local rise = easeOut(window(t, rise0, at + 0.02), 2)
		local k = easeOut(window(t, at, at + dur), 1.6)
		local r = r0 + (r1 - r0) * k
		local flare = 1 - window(t, at + dur, at + dur + 0.35)
		local crumble = window(t, at + dur + 0.12, st.tailUntil)
		local chord = 2 * r * math.sin(span / n) * 1.04
		local best = 0
		for _, s in segs do
			local pos = origin + s.radial * r
			local hidden = (handoff and s.keep and t >= handoff) or nearCamera(pos, 10)
			if hidden then
				parkWall(s.wall)
			else
				local h = H * rise * (if s.keep then 1 else (1 - 0.85 * crumble))
				local alpha = if s.keep then 1 else 1 - crumble ^ 1.5
				local base = CFrame.lookAlong(pos, -s.radial) -- face toward the caster (and the follow camera)
				local lean = -rad(12) * math.sin(math.pi * k) -- leans away while it is shoved
				setWall(s.wall, base, chord, h, alpha, 0.35 + 0.65 * flare, lean)
				best = math.max(best, h * alpha)
			end
			if s.scorch then
				s.scorch(origin + s.radial * r0, pos, 1.4, (if t >= at then 1 else 0) * (1 - window(t, st.tailUntil - 0.25, st.tailUntil)), 0)
			end
		end
		stamp(st, opts.name or "battlements", best)
		moveLight(light, origin + dir * r + UP * (H * 0.6), 1.4 * flare * rise)
		if not fired and t >= at then
			fired = true
			cue(opts.cue or "HornBrace", st, origin + dir * r0)
			local horn = hornPoint(st) or (origin + UP * 3)
			hornSpark(st, horn + dir * 1.5, 10, 0.4)
			skid(st, origin + dir * (r0 + 2), radius * 1.2, 0.6)
		end
		if not ended and t >= at + dur then
			ended = true
			local front = origin + dir * r1
			hornSpark(st, front + UP * (H * 0.7), H * 2.2, 0.45)
			brickDust(st, front + UP * 2.5, radius * 1.1, 0.9)
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	local side = if st.beat == 2 then -1 else 1
	if st.finisher or st.beat == 3 then
		-- Finisher: both horns drive five battlements 14 tall with banners; the middle three stay (the planted wall).
		arcFront(st, { n = 5, height = 14, banner = true, keep = true, reach = 23, name = "battlementWall", cue = "HornBraceWall" })
		st.perform = function(t, motion)
			local load, strike, recover = swingWeights(t, st.windupAt, st.releaseAt, 0.18, 0.3)
			crouch(motion, load, 0.5)
			pose(motion, "head", rot(-26, 0, 0), load)
			pose(motion, "head", rot(26, 0, 0), strike)
			pose(motion, "hornL", rot(10, 0, 0), strike)
			pose(motion, "hornR", rot(10, 0, 0), strike)
			lunge(motion, 2.2, strike)
			spread(motion, -14, 18, strike + recover * 0.5)
			pose(motion, "hindL", rot(-28, 0, 0), strike)
			pose(motion, "hindR", rot(-28, 0, 0), strike)
			pose(motion, "tail", rot(35, 0, 0), strike)
			pose(motion, "jaw", rot(-18, 0, 0), strike)
		end
		return
	end
	if side > 0 then
		arcFront(st, { n = 5, height = 10, name = "battlements", cue = "HornBrace" })
	else
		arcFront(st, { n = 4, height = 11, name = "battlements", cue = "HornBrace" })
	end
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.22)
		hornThrust(motion, side, load, strike)
	end
end

-- E · Sunfoil bulwark (NOVA, D-M x1.15: part 1 the eruption with Guard, part 2 the outward fall sweeping to the edge).
-- Four walls 24 tall erupt round the caster on a 10 x 10 square (half-side 5); the side whose face would look at the
-- camera is left open (the box never stands between the camera and the caster), so three walls stand, glowing
-- sunfoil gold at the top edges while they guard, then fall outward to 60 degrees like a box opening (tops land at
-- ~25.8, the D-M x1.15 edge +2%), slam, and crumble back into the floor over the tail.
-- D4 (10 Dec, b56 lead): a wall face that stands between the camera and the caster (orbit, or a box that falls toward
-- the camera) fades to 0.15 opacity while it occludes, and back when it clears. Returns 0..1 occlusion for a wall of
-- half-length `half` and height `h` whose floor centre is `mid`, outward normal `normal` and fall angle `fallA`.
local function wallOcclusion(mid, normal, half, h, fallA)
	local camera = Workspace.CurrentCamera
	if not camera then
		return 0
	end
	local cam = camera.CFrame.Position
	local char = player and player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local focus = if root then root.Position else mid - normal * half
	-- the wall's plane, leaning outward by fallA about its floor line
	local axis = UP:Cross(normal)
	local up = UP * math.cos(fallA) + normal * math.sin(fallA)
	local n = axis:Cross(up)
	local a, b = (cam - mid):Dot(n), (focus - mid):Dot(n)
	local occ = 0
	if a * b < 0 then
		local hit = cam + (focus - cam) * (a / (a - b))
		local d = hit - mid
		local lateral, height = math.abs(d:Dot(axis)), d:Dot(up)
		if lateral < half + 1.5 and height > -1 and height < h + 1 then
			occ = 1
		end
	end
	local top = mid + up * h * 0.5
	if nearCamera(top, 12) or nearCamera(mid, 10) then
		occ = 1
	end
	return occ
end

local E_H = 24
local E_HALF = 6.5 -- r1: the box stands 4 ahead of the caster (kit E parts forward = 4); the caster is inside its back edge
local E_FALL = 48 -- r1: tops land at 6.5 + 24 sin 48 = 24.3 from the box centre (D-M x1.15 = 25.3; corners 25.2)

function Moves.E(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local p1 = parts[1] or fp
	local center = typeof(p1.origin) == "Vector3" and p1.origin or (st.origin or Vector3.zero)
	local radius = p1.radius or 25
	local _, dir = frameOf(st)
	local r0 = st.releaseAt
	local eruptAt = partAt(st, 1)
	local fallAt = partAt(st, 2)
	local fallDur = 0.25
	local toCam = towardCamera(center)
	local sides = {}
	for k = 0, 3 do
		local a = math.atan2(dir.X, dir.Z) + k * math.pi / 2
		local normal = Vector3.new(math.sin(a), 0, math.cos(a)) -- outward
		if normal:Dot(toCam) < math.cos(rad(50)) then
			table.insert(sides, { normal = normal, wall = newWall(st, { banner = true, rim = true }), scorch = newScorch(st, true) })
		end
	end
	local light = castLight(st, GLOW, 34)
	local landed, erupted = false, false
	st.perform = function(t, motion)
		local rear = smooth(window(t, st.windupAt, r0 - 0.12)) * (1 - smooth(window(t, r0 - 0.12, r0)))
		local planted = smooth(window(t, r0 - 0.12, r0)) * (1 - smooth(window(t, fallAt + 0.3, st.tailUntil - 0.3)))
		local heave = smooth(window(t, fallAt - 0.15, fallAt + 0.05)) * (1 - smooth(window(t, fallAt + 0.35, fallAt + 0.8)))
		bellow(motion, rear, rear * 0.5)
		-- the stamp at release: both forefeet down, head low between the walls (bracing while they guard)
		spread(motion, -10, 22, planted)
		crouch(motion, planted * 0.7, 0.5)
		pose(motion, "head", rot(-20, 0, 0), planted * (1 - heave))
		-- the heave as the walls fall: the horn throws up and out
		pose(motion, "head", rot(34, 0, 0), heave)
		pose(motion, "jaw", rot(-26, 0, 0), heave)
		pose(motion, "tail", rot(30, 0, 0), heave + rear)
	end
	addLayer(st, function(t)
		if t < r0 - 0.14 then
			stamp(st, "bulwarkLoad", window(t, st.windupAt, r0))
			return true
		end
		local rise = easeOut(window(t, r0 - 0.14, eruptAt + 0.06), 2.4)
		local f = window(t, fallAt - 0.02, fallAt + fallDur)
		local fallA = rad(E_FALL) * f * f
		local guard = 1 - window(t, fallAt, fallAt + 0.4)
		local fade = window(t, fallAt + 0.7, st.tailUntil)
		local best = 0
		for _, s in sides do
			local axis = UP:Cross(s.normal)
			local base = CFrame.lookAlong(center + s.normal * E_HALF, -s.normal) -- face inward (toward the caster)
			local h = E_H * rise * (1 - 0.7 * fade)
			local occ = wallOcclusion(center + s.normal * E_HALF, s.normal, E_HALF + 0.6, h, fallA)
			s.occ = (s.occ or 0) + (occ - (s.occ or 0)) * 0.35 -- eased over a few frames (no pop)
			setWall(s.wall, base, E_HALF * 2 + 1.2, h, (1 - fade ^ 1.6) * (1 - 0.85 * s.occ), 0.4 + 0.6 * guard, -fallA)
			best = math.max(best, h * math.cos(fallA) * (1 - fade))
			local reach = E_HALF + E_H * math.sin(fallA)
			s.scorch(center + s.normal * E_HALF - axis * 0.01, center + s.normal * (E_HALF + 0.02 + (reach - E_HALF) * (if f > 0.9 then 1 else 0)),
				E_HALF * 2, if f > 0.9 then 1 - fade else 0, 0.6 * (1 - fade))
		end
		stamp(st, "bulwark", best)
		stamp(st, "guardGlow", guard * rise)
		moveLight(light, center + UP * 14, 2.0 * rise * (0.4 + 0.6 * guard) * (1 - fade))
		if not erupted and t >= eruptAt then
			erupted = true
			cue("BulwarkRise", st, center)
			sburst(st, "SunfoilFlare", { at = cameraFacing(center + UP * 22), size = 34, lifetime = 0.8, color = TINT })
			for _, s in sides do
				sburst(st, "WallRise", { at = cameraFacing(center + s.normal * E_HALF + UP * 8), size = 30, lifetime = 0.9, color = TINT })
			end
			skid(st, center, radius * 1.0, 0.6)
		end
		if not landed and t >= fallAt + fallDur then
			landed = true
			cue("BulwarkFall", st, center)
			for _, s in sides do
				local land = center + s.normal * (E_HALF + E_H * math.sin(rad(E_FALL)) * 0.7)
				brickDust(st, land + UP * 3, 26, 1.2)
				hornSpark(st, land + UP * (E_H * math.cos(rad(E_FALL))), 22, 0.5)
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 6, radius * 0.97, fallAt + fallDur, fallAt + fallDur + 0.9))
end

-- F · Rampart roll (RUSH, L-L x0.85, dash 72). A crouch, then the charge behind a tower shield of light on the horn
-- (umber slab, gold frame, banner-red chevron; it follows the horn every frame). Behind the rhino a zigzag rampart of
-- battlements 14 tall rises segment by segment as it passes (each yawed 35 degrees off the lane so its face reads from
-- the follow camera, never end-on), then collapses sideways across the lane, alternating left and right (part 2).
local F_H = 14
local F_SEG = 12

function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local p1 = (fp.parts and fp.parts[1]) or fp
	local length = p1.length or 80
	local width = p1.width or 22
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = partAt(st, 1)
	local dur = math.max(0.1, sweepOf(st))
	local collapseAt = partAt(st, 2)
	local n = if reduced then 4 else 6
	local segs = {}
	for j = 1, n do
		local s = if j % 2 == 1 then 1 else -1 -- falls toward side s
		-- Studio 3 Dec: the rampart rises AHEAD along the path in a wave over the wind-up (the follow camera sees it
		-- standing down the lane at release), the charge runs between the staggered segments, and they collapse
		-- sideways behind it on part 2. Rising behind the charge left it behind the follow camera after the dash.
		local along = 10 + (j - 0.5) / n * (length * 0.94 - 10)
		local axis = (dir * math.cos(rad(35)) + right * s * math.sin(rad(35))).Unit
		local normal = Vector3.new(-axis.Z, 0, axis.X)
		if normal:Dot(right * s) < 0 then
			normal = -normal
		end
		segs[j] = { s = s, along = along, axis = axis, normal = normal, pos = origin + dir * along - right * s * 6,
			wall = newWall(st, { banner = j % 2 == 0 }), landed = false, delay = (j - 1) * 0.02 }
	end
	-- The tower shield: an umber slab with a gold frame and a banner-red chevron, carried on the horn.
	local shield = {
		slab = own(st, "Block", UMBER, Enum.Material.SmoothPlastic, Vector3.one, "studs"),
		frame = { own(st, "Block", GLOW, NEON, Vector3.one, "BeamCylinder"), own(st, "Block", GLOW, NEON, Vector3.one, "BeamCylinder"),
			own(st, "Block", GLOW, NEON, Vector3.one, "BeamCylinder"), own(st, "Block", GLOW, NEON, Vector3.one, "BeamCylinder") },
		chevron = own(st, "Block", RED, Enum.Material.SmoothPlastic, Vector3.one, "GlassPane", "Z"),
	}
	local edges = { newScorch(st, true), newScorch(st, true) }
	local light = castLight(st, GLOW, 24)
	local lastSpark = 0
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.04))
		local dash = smooth(window(t, r0 - 0.05, r0 + 0.03)) * (1 - smooth(window(t, at + dur, at + dur + 0.25)))
		crouch(motion, load * (1 - dash), 0.8)
		pose(motion, "head", rot(-24, 0, 0), load + dash) -- horn level, the shield ahead
		pose(motion, "spine", rot(-5, 0, 0), dash)
		-- a gallop: fore and hind pairs swing in opposition at 8 Hz
		local g = math.sin((t - r0) * 2 * math.pi * 8)
		pose(motion, "foreL", rot(35 * g, 0, 0), dash)
		pose(motion, "foreR", rot(35 * g, 0, 0), dash)
		pose(motion, "hindL", rot(-35 * g, 0, 0), dash)
		pose(motion, "hindR", rot(-35 * g, 0, 0), dash)
		lift(motion, 0.35 * math.abs(g), dash)
		pose(motion, "tail", rot(40, 0, 0), dash)
		pose(motion, "earL", rot(-30, 0, 20), dash)
		pose(motion, "earR", rot(-30, 0, -20), dash)
	end
	addLayer(st, function(t)
		local root = casterRoot(st)
		local casterPos = (root and root.Position) or origin
		local horn = hornPoint(st) or (casterPos + UP * 3)
		-- the shield: grows on the horn over the wind-up, held through the charge, breaks at its end
		local grow = easeOut(window(t, st.windupAt + 0.1, r0), 2)
		local gone = window(t, at + dur + 0.05, at + dur + 0.25)
		local sa = grow * (1 - gone)
		local sw, sh = 6.5 * grow, 8.5 * grow
		local scf = CFrame.lookAlong(horn + dir * 2.2 + UP * (sh * 0.25), dir)
		if shield.slab then
			shield.slab.Size = Vector3.new(math.max(0.1, sw), math.max(0.1, sh), 0.5)
			shield.slab.CFrame = scf
			shield.slab.Transparency = 1 - sa
		end
		for i, fr in shield.frame do
			if fr then
				local vertical = i <= 2
				fr.Size = if vertical then Vector3.new(0.45, math.max(0.1, sh), 0.6) else Vector3.new(math.max(0.1, sw), 0.45, 0.6)
				local off = if vertical then Vector3.new((if i == 1 then -1 else 1) * sw * 0.5, 0, 0.05) else Vector3.new(0, (if i == 3 then -1 else 1) * sh * 0.5, 0.05)
				fr.CFrame = scf * CFrame.new(off)
				fr.Transparency = 1 - sa
			end
		end
		if shield.chevron then
			shield.chevron.Size = Vector3.new(math.max(0.1, sw * 0.5), math.max(0.1, sw * 0.5), 0.3)
			shield.chevron.CFrame = scf * CFrame.new(0, sh * 0.08, 0.3) * CFrame.Angles(0, 0, rad(45))
			shield.chevron.Transparency = 1 - sa
		end
		stamp(st, "towerShield", sh * sa)
		moveLight(light, horn + dir * 3, 1.3 * sa)
		if t < r0 - 0.05 then
			stamp(st, "rampartLoad", window(t, st.windupAt, r0))
			return true
		end
		if not st.launched then
			st.launched = true
			cue("RampartCharge", st, origin)
			skid(st, origin, 18, 0.6)
			burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 3, dir), size = 22, lifetime = 0.4, direction = dir })
		end
		local dashing = t < at + dur + 0.05
		if dashing and t - lastSpark > (if reduced then 0.1 else 0.05) then
			lastSpark = t
			hornSpark(st, horn + dir * 3, 12, 0.35)
		end
		if not st.shieldBroke and t >= at + dur + 0.05 then
			st.shieldBroke = true
			hornSpark(st, horn + dir * 3 + UP * 2, 26, 0.5, TINT_RED)
		end
		-- the rampart: each segment rises as the charge passes it, then collapses sideways (part 2)
		local k = window(t, at - 0.02, at + dur)
		local front = length * k
		local fade = window(t, collapseAt + 0.45, st.tailUntil)
		local best = 0
		for _, sg in segs do
			local passAt = st.windupAt + 0.05 + (r0 - 0.2 - st.windupAt) * (sg.along / length)
			if t < passAt or nearCamera(sg.pos, 18) then -- r1: 12 left a pale segment filling the frame edge as the camera passed
				parkWall(sg.wall)
				continue
			end
			local rise = easeOut(window(t, passAt, passAt + 0.16), 2)
			local f = window(t, collapseAt - 0.24 + sg.delay, collapseAt + sg.delay * 0.5)
			local fall = rad(85) * f * f
			local base = CFrame.lookAlong(sg.pos, sg.normal)
			local h = F_H * rise * (1 - 0.6 * fade)
			setWall(sg.wall, base, F_SEG, h, 1 - fade ^ 1.5, 0.35 + 0.65 * (1 - f), fall)
			best = math.max(best, h * math.cos(fall) * (1 - fade))
			if f >= 1 and not sg.landed then
				sg.landed = true
				local land = sg.pos + sg.normal * (F_H * 0.6)
				if not reduced or sg.s > 0 then
					brickDust(st, land + UP * 2.5, 22, 1.0)
				end
				hornSpark(st, land + UP * 1.2, 14, 0.4)
			end
		end
		stamp(st, "rampart", best)
		for i, set in edges do
			local s = if i == 1 then 1 else -1
			local a = origin + right * s * (width * 0.46)
			set(a, a + dir * math.max(0.5, front), 1.2, (if t >= at then 1 else 0) * (1 - fade), 0.6 * (1 - window(t, at + dur, collapseAt + 0.4)))
		end
		if not st.collapsed and t >= collapseAt then
			st.collapsed = true
			cue("RampartCollapse", st, origin + dir * length * 0.5)
			skid(st, origin + dir * length * 0.5, width * 2, 0.7)
		end
		return t < st.tailUntil
	end)
end

-- R · Gate swing (WALL, F-M x0.85, Stun). Two gate doors 22 x 22 (battlements with a banner-red band) rise standing
-- open along the fan's sides, hinged at posts 24 ahead and 22 out, and slam shut across the fan from both sides at
-- contact (a 90-degree swing in 0.32 s, ending face-on to the follow camera); a white-gold bar flashes up the seam
-- where they meet. The closed gates stay as the planted wall (hand-off to the wall registry, style "gate").
local R_GATE = 20 -- Studio 3 Dec: 24/22 put the hinge posts 32.6 out, past the F-M edge 27.2 (law 10)
local R_POST = 16
local R_H = 22

function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 27
	local r0 = st.releaseAt
	local at = st.contactAt or r0
	local swing0 = math.max(r0 - 0.3, at - 0.32)
	local target = origin + dir * 6
	local doors = {}
	for _, s in { -1, 1 } do
		table.insert(doors, { s = s, post = origin + dir * R_GATE + right * s * R_POST,
			wall = newWall(st, { band = true, rim = true }), scorch = newScorch(st, false) })
	end
	local seam = own(st, "Block", MORTAR, NEON, Vector3.one, "BeamCylinder")
	local seamEdge = own(st, "Block", RED_HOT, NEON, Vector3.one, "GlassPane", "Z")
	local light = castLight(st, GLOW, 30)
	local handoff = at + 0.15
	st.wallHandoff = handoff
	local slammed = false
	st.perform = function(t, motion)
		local haul = smooth(window(t, st.windupAt, swing0))
		local slam = smooth(window(t, swing0, at)) * (1 - smooth(window(t, at + 0.3, st.tailUntil - 0.2)))
		-- hauls the left door with the horn, then the right, then stamps and snorts at the slam
		pose(motion, "head", rot(-10, 28, 0), haul * (1 - slam))
		pose(motion, "head", rot(-14, -28, 0), slam * (1 - window(t, at, at + 0.1)))
		pose(motion, "spine", rot(0, 10, 0), haul * (1 - slam))
		pose(motion, "spine", rot(0, -10, 0), slam)
		stamp1(motion, 1, haul * (1 - slam), slam)
		stamp1(motion, -1, haul * (1 - slam), slam)
		pose(motion, "jaw", rot(-28, 0, 0), smooth(window(t, at - 0.05, at + 0.05)) * (1 - smooth(window(t, at + 0.3, at + 0.6))))
		pose(motion, "tail", rot(25, 0, 0), slam)
	end
	addLayer(st, function(t)
		local appear = easeOut(window(t, st.windupAt + 0.08, swing0 - 0.05), 2)
		local sw = window(t, swing0, at)
		local theta = rad(90) * sw * sw -- accelerates into the slam
		local bounce = rad(4) * math.sin(math.pi * window(t, at, at + 0.18)) -- a recoil off the seam
		local best = 0
		for _, d in doors do
			local openDir = -dir
			local closedDir = -right * d.s
			local th = theta - bounce
			local u = (openDir * math.cos(th) + closedDir * math.sin(th)).Unit
			local centre = d.post + u * (R_POST * 0.5)
			local n = Vector3.new(-u.Z, 0, u.X)
			if n:Dot(flat(target - centre)) < 0 then
				n = -n
			end
			if t >= handoff then
				parkWall(d.wall)
			else
				local h = R_H * appear
				setWall(d.wall, CFrame.lookAlong(centre, n), R_POST, h, appear, 0.4 + 0.6 * window(t, swing0, at), 0)
				best = math.max(best, h)
			end
			-- the skid of the door's free end across the floor
			d.scorch(d.post + openDir * R_POST, d.post + u * R_POST, 1.2, if sw > 0 then 1 - window(t, at + 0.4, st.tailUntil) else 0, 0)
		end
		stamp(st, "gateDoors", best)
		local flash = smooth(window(t, at - 0.03, at)) * (1 - window(t, at + 0.05, at + 0.4))
		local seamPos = origin + dir * R_GATE + UP * (R_H * 0.5)
		if seam then
			seam.Size = Vector3.new(1.4, R_H * 1.08, 1.4)
			seam.CFrame = CFrame.lookAlong(seamPos - dir * 1.6, dir)
			seam.Transparency = 1 - flash
		end
		if seamEdge then
			seamEdge.Size = Vector3.new(2.6, R_H * 1.1, 0.6)
			seamEdge.CFrame = CFrame.lookAlong(seamPos - dir * 1.2, dir)
			seamEdge.Transparency = 1 - flash * 0.85
		end
		stamp(st, "gateSeam", R_H * flash)
		moveLight(light, seamPos - dir * 4, 2.2 * flash + 0.5 * appear * (1 - window(t, at + 0.4, st.tailUntil)))
		if not slammed and t >= at then
			slammed = true
			cue("GateSlam", st, seamPos)
			sburst(st, "GateSlam", { at = cameraFacing(seamPos - dir * 2), size = 46, lifetime = 0.7, color = TINT })
			brickDust(st, origin + dir * R_GATE + UP * 3, 40, 1.2)
			skid(st, origin + dir * (R_GATE - 6), radius * 1.6, 0.7)
		end
		return t < st.tailUntil
	end)
end

-- ── Q set piece: a warm dusk grade, one per client ───────────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter: it captures the base once for every overlapping sky cast and restores it when
-- the last one ends. The grade darkens the world a step toward a warm umber dusk so the citadel's mortar and banners
-- carry the light (no thick Atmosphere: it hides far lines past ~25 studs).
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.2, fullAt = st.releaseAt, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("L17") or nil
	if not piece then
		return nil
	end
	sk.piece = piece
	if piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare") }
	end
	ashSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	if sk.piece then
		sk.piece:Pop() -- the grade and the Atmosphere return to base once no other sky cast holds them
	end
	if ashSky == sk then
		ashSky = nil
	end
end

local function stepSky(now)
	local sk = ashSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 140) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- Siege dusk: a step darker with more contrast and a warm umber tint, so the citadel's mortar light and banners carry
	-- the frame; the atmosphere colour warms but its density is left alone (thick Atmosphere hides far lines).
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.12 * amount, Brightness = (if sk.reduced then -0.05 else -0.09) * amount, -- r1: -0.13 sank the citadel to umber
			Contrast = 0.14 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 196), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(150, 104, 70), amount * 0.6),
			Decay = a.Decay:Lerp(Color3.fromRGB(92, 54, 30), amount * 0.6),
			Haze = a.Haze + (math.max(a.Haze, 0.6) - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
		} or nil,
	})
end

-- Q · Citadel fold (CAGE, MULTI of six D-XL parts centred 56 ahead; Tier 3: two phases). Framing and timeline in the
-- PROGRESS Decisions. Wind-up: the citadel rises brick by brick round the field ahead (four towers 55 tall at the
-- corners of a square of half-side 28 yawed 20 degrees off the aim, curtain walls 24 tall between them, banners), the
-- rhino stamping like a foreman. Phase 1 (part 1): the gates lock: a banner-red double gate slams in the near wall and
-- a white-gold bar flashes up its seam; every mortar line peaks (the identity frame: the citadel standing, seen from
-- outside its near wall). Phase 2: the rhino bellows; the walls fold inward one after another, near wall first (parts
-- 2-5: near, left, right, far), each landing in umber dust; the four towers fall onto the centre last (part 6), a
-- white-gold crash and a column of umber dust. The camera is never inside: the caster stands outside the citadel.
-- Rework r1 (3 Dec): centre 88 ahead (kit Q parts forward = 88), yaw 22 (the four corners spread across the frame at
-- lateral +-16 / +-37, none stacked behind another), curtain walls 20 so the 55-tall towers stand clearly above them,
-- towers 10 wide with brick-clad faces, crenellated crowns and pennants (r1: it read as one curved drum close up).
local Q_TOWER = 55
local Q_WALL = 20
local Q_HALF = 24 -- r1: 28 put the 10-wide towers' plinths and crowns past the D-XL edge (law 10 drawn art p95 0.21); D-XL x1.1 = 44
local Q_YAW = 20 -- r2: centre 56: three-quarter; the near tower stands right of the caster, the left and far towers clear of it (0 hid both far towers behind the gate towers; 34 put the near tower across the caster)
local Q_TW = 10 -- tower width

-- A tower (rework r1): a sandstone shaft aligned with the citadel square, its two camera-side faces clad in stacked
-- BrickWall courses (each course's merlons read as a tier; the top course overhangs as the crenellated crown) with
-- burnt-umber outline hulls, white-gold mortar bands at the joints, a sienna plinth, and a banner-red pennant on a gold
-- pole above the crown. place(base, fall, alpha, k, glow, faceCam): base = CFrame at its floor centre, LookVector
-- toward the field centre; fall = radians toward the centre; k 0..1 = how much of it has risen.
-- r1: the citadel stands in the dusk grade with the sun behind it from the follow camera, so its camera-side faces
-- are lit a step brighter than the field walls (they read umber-dark in SAND) and still land on ochre sandstone.
local SAND_Q = Color3.fromRGB(240, 178, 104)

local function newTower(st, f)
	local reduced = st.quality == "Reduced"
	local nV = if reduced then 2 else 4
	local tw = {
		-- the shaft is itself a BrickWall mesh scaled to a square column (its merlons crown the top), never a plain block
		core = mesh(st, "BrickWall", { material = Enum.Material.SmoothPlastic, color = SAND_Q, outline = false, size = Vector3.one, cframe = PARK }),
		bands = {},
		faces = { {}, {} },
		pole = own(st, "Block", GLOW, NEON, Vector3.one, "BeamCylinder"),
		pennant = own(st, "Block", RED, Enum.Material.SmoothPlastic, Vector3.one, "GlassPane", "X"),
		pennantTip = if not reduced then own(st, "Block", RED_HOT, NEON, Vector3.one, "GlassPane", "X") else nil,
	}
	tw.bandY = if reduced then { 0.5 } else { 0.25, 0.5, 0.75 } -- white-hot mortar bands (own-part budget at Reduced)
	for i = 1, #tw.bandY do
		tw.bands[i] = own(st, "Block", WHITE_HOT, NEON, Vector3.one)
	end
	for fi = 1, 2 do
		for i = 1, nV do
			tw.faces[fi][i] = mesh(st, "BrickWall", { material = Enum.Material.SmoothPlastic, color = SAND_Q, outline = true,
				outlineColor = UMBER, size = Vector3.one, cframe = PARK })
		end
	end
	local align = CFrame.lookAlong(Vector3.zero, f)
	local normals = { f, -f, Vector3.new(-f.Z, 0, f.X), Vector3.new(f.Z, 0, -f.X) }
	local segH = Q_TOWER / nV
	function tw.place(base, fall, alpha, k, glow, faceCam)
		local inward = unitFlat(base.LookVector, f)
		local tf = CFrame.new(base.Position) * CFrame.fromAxisAngle(UP:Cross(inward), fall)
		local H = Q_TOWER * k
		local function put(p, size, localCf, a)
			if p then
				if alpha * a <= 0.003 or size.Y < 0.05 then
					p.Transparency = 1
					p.CFrame = PARK
				else
					p.Size = size
					p.CFrame = tf * localCf
					p.Transparency = 1 - alpha * a
				end
			end
		end
		if tw.core then
			if alpha <= 0.003 or H < 0.4 then
				tw.core:SetTransparency(1)
				tw.core:PivotTo(PARK)
			else
				tw.core:SetSize(Vector3.new(Q_TW, H, Q_TW))
				tw.core:PivotTo(tf * align)
				tw.core:SetTransparency(1 - alpha)
			end
		end
		for i, b in tw.bands do
			local y = Q_TOWER * tw.bandY[i]
			put(b, Vector3.new(Q_TW + 2.3, if H > y + 0.5 then 0.55 else 0, Q_TW + 2.3), align * CFrame.new(0, y, 0), 0.3 + 0.7 * glow)
		end
		-- the two faces toward the camera get the brick courses
		local cam = unitFlat(faceCam or -inward, -inward)
		local order = table.clone(normals)
		table.sort(order, function(a, b)
			return a:Dot(cam) > b:Dot(cam)
		end)
		for fi = 1, 2 do
			local n = order[fi]
			for i, h in tw.faces[fi] do
				if h then
					local y0 = (i - 1) * segH
					local ph = math.clamp(H - y0, 0, segH)
					if alpha <= 0.003 or ph < 0.4 then
						h:SetTransparency(1)
						h:PivotTo(PARK)
					else
						local top = i == #tw.faces[fi]
						local wdt = if top then Q_TW + 2.6 else Q_TW + 0.4
						h:SetSize(Vector3.new(wdt, ph, if top then 1.8 else 1.2))
						h:PivotTo(tf * CFrame.lookAlong(n * (Q_TW * 0.5 + (if top then 0.9 else 0.6)) + UP * y0, n))
						h:SetTransparency(1 - alpha)
					end
				end
			end
		end
		local top = k >= 0.98
		local side = order[1]:Cross(UP) -- the pennant flies across the camera's view, side-on
		put(tw.pole, Vector3.new(0.5, if top then 12 else 0, 0.5), CFrame.new(0, H + 6, 0), 1)
		put(tw.pennant, Vector3.new(0.25, if top then 4.5 else 0, 8), CFrame.lookAlong(UP * (H + 9.6) + side * 4, side), 1)
		put(tw.pennantTip, Vector3.new(0.3, if top then 4.6 else 0, 1.2), CFrame.lookAlong(UP * (H + 9.6) + side * 8.4, side), 0.9)
	end
	return tw
end

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local p1 = partsFp[1] or {}
	local center = typeof(p1.origin) == "Vector3" and p1.origin or (typeof(fp.origin) == "Vector3" and fp.origin) or (st.origin or Vector3.zero)
	local fieldR = p1.radius or 40
	local _, dir = frameOf(st)
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local at = {}
	for i = 1, 6 do
		at[i] = partAt(st, i)
	end
	local lockAt, crashAt = at[1], at[6]
	local sky = acquireSky(st, center)
	if sky and sky.fullAt > lockAt then
		sky.fullAt = lockAt
	end
	local toCam = towardCamera(center)
	-- the square's axes: forward f (yawed off the aim) and right r
	local ya = math.atan2(dir.X, dir.Z) + rad(Q_YAW)
	local f = Vector3.new(math.sin(ya), 0, math.cos(ya))
	local r = Vector3.new(-f.Z, 0, f.X)
	-- Which square side faces the camera (the near wall, folds first); then left, right, far.
	local sideDirs = { -f, -r, r, f }
	table.sort(sideDirs, function(a, b)
		return a:Dot(toCam) > b:Dot(toCam)
	end)
	local near, far = sideDirs[1], sideDirs[4]
	local mids = { sideDirs[2], sideDirs[3] }
	if mids[1]:Dot(Vector3.new(-toCam.Z, 0, toCam.X)) < mids[2]:Dot(Vector3.new(-toCam.Z, 0, toCam.X)) then
		mids[1], mids[2] = mids[2], mids[1]
	end
	local order = { near, mids[1], mids[2], far }

	-- Curtain walls: three battlement segments each between the towers, faces outward.
	local wallsQ = {}
	local segN = if reduced then 2 else 3
	local inner = Q_HALF * 2 - Q_TW
	for k, out in order do
		local axis = UP:Cross(out)
		local segs = {}
		for j = 1, segN do
			local off = ((j - 0.5) / segN - 0.5) * inner
			local gate = k == 1 and j == math.ceil(segN / 2)
			segs[j] = { pos = center + out * Q_HALF + axis * off, wall = newWall(st, { banner = not gate and j % 2 == 1, band = gate, rim = not reduced, color = SAND_Q, mortarK = if reduced then 3.4 else 2.6, cap = true, noShadow = true }), -- r1: own-part budget (Full 100 / Reduced 45)
				gate = gate, delay = (j - 1) * 0.12 + (k - 1) * 0.08 }
		end
		wallsQ[k] = { out = out, axis = axis, segs = segs, foldAt = at[k + 1], landed = false }
	end
	-- The gate: a banner-red double door slab on the near wall's middle segment and its white-gold seam bar.
	local gateDoors = { own(st, "Block", RED, Enum.Material.SmoothPlastic, Vector3.one, "BrickWall"), own(st, "Block", RED, Enum.Material.SmoothPlastic, Vector3.one, "BrickWall") }
	local gateSeam = own(st, "Block", WHITE_HOT, NEON, Vector3.one, "BeamCylinder")
	-- Towers at the corners.
	local towers = {}
	for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
		local pos = center + f * (c[2] * Q_HALF) + r * (c[1] * Q_HALF)
		table.insert(towers, { pos = pos, tw = newTower(st, f), riseAt = w0 + 0.1 + 0.08 * #towers,
			lamp = castLight(st, GLOW, 45) }) -- r1: amber fill on its camera faces (both qualities: Reduced read umber without)
	end
	local edge = mesh(st, "RingTorus", { material = Enum.Material.SmoothPlastic, color = UMBER, outline = false, size = Vector3.one, cframe = PARK })
	local light = castLight(st, GLOW, 60)
	-- r1: an amber fill on the camera-side faces (the sun is behind the citadel from the follow camera: the faces read
	-- umber-dark without it)
	local faceLight = castLight(st, GLOW, 60)

	st.perform = function(t, motion)
		-- the foreman: stamps through the rise (alternate forefeet, 3 a second)
		local build = smooth(window(t, w0, w0 + 0.2)) * (1 - smooth(window(t, r0 - 0.2, r0)))
		local ph = (t - w0) * 3
		local side = if math.floor(ph) % 2 == 0 then 1 else -1
		local u = ph % 1
		stamp1(motion, side, build * smooth(u * 2), build * smooth(u * 2 - 1))
		pose(motion, "head", rot(8 * math.sin(ph * math.pi), 0, 0), build)
		-- the lock and the bellow
		local roar = smooth(window(t, r0 - 0.1, r0 + 0.1)) * (1 - smooth(window(t, at[2] - 0.1, at[2] + 0.1)))
		bellow(motion, roar, roar)
		-- a stamp for each fold
		for i = 2, 5 do
			local s = smooth(window(t, at[i] - 0.25, at[i] - 0.1)) * (1 - smooth(window(t, at[i] - 0.1, at[i] + 0.05)))
			local d = smooth(window(t, at[i] - 0.1, at[i])) * (1 - smooth(window(t, at[i] + 0.05, at[i] + 0.2)))
			stamp1(motion, if i % 2 == 0 then 1 else -1, s, d)
		end
		-- braced, head low, as the towers fall
		local brace = smooth(window(t, at[5] + 0.1, crashAt - 0.2)) * (1 - smooth(window(t, crashAt + 0.4, st.tailUntil - 0.2)))
		spread(motion, -12, 24, brace)
		crouch(motion, brace, 0.6)
		pose(motion, "head", rot(-22, 0, 0), brace)
		pose(motion, "tail", rot(30, 0, 0), brace)
	end

	-- Rise, lock and folds.
	addLayer(st, function(t)
		local lockFlash = smooth(window(t, lockAt - 0.05, lockAt)) * (1 - window(t, lockAt + 0.1, lockAt + 0.55))
		local mortarGlow = 0.35 + 0.65 * math.max(lockFlash, 0.5 * (1 - window(t, at[2], at[2] + 0.4)) * smooth(window(t, lockAt - 0.3, lockAt)))
		local bestWall, bestTower = 0, 0
		-- curtain walls: course by course (stepped growth) from 0.3 s into the wind-up, folding inward on their part
		local wallFrom, wallTo = w0 + 0.3, r0 - 0.15
		for k, wq in ipairs(wallsQ) do
			local fk = window(t, wq.foldAt - 0.3, wq.foldAt)
			local fall = -rad(88) * fk * fk -- inward: away from the outward face
			local fade = window(t, crashAt + 0.3, st.tailUntil)
			for _, sg in wq.segs do
				local g = window(t, wallFrom + sg.delay, wallTo - 0.2 + sg.delay * 0.5)
				local steps = 6
				local course = math.min(1, (math.floor(g * steps) + smooth((g * steps) % 1)) / steps)
				if nearCamera(sg.pos, 14) then
					parkWall(sg.wall)
				else
					local base = CFrame.lookAlong(sg.pos, wq.out)
					local h = Q_WALL * course
					local glow = mortarGlow * (if course < 1 then 0.6 + 0.4 * ((g * steps) % 1) else 1)
					setWall(sg.wall, base, inner / segN * 0.99, h, 1 - fade ^ 1.4, glow, fall)
					bestWall = math.max(bestWall, h * math.cos(fall))
				end
			end
			if fk >= 1 and not wq.landed then
				wq.landed = true
				local land = center + wq.out * (Q_HALF - Q_WALL * 0.6)
				cue("WallFold", st, land)
				brickDust(st, land + UP * 4, 50, 1.3)
				skid(st, land, 46, 0.7)
				if k == 1 or not reduced then
					hornSpark(st, center + wq.out * (Q_HALF - Q_WALL) + UP * 1.5, 30, 0.45)
				end
			end
		end
		stamp(st, "curtainWalls", bestWall)
		-- the gate: two red doors slam together in the near wall's middle segment at the lock
		local nearW = wallsQ[1]
		local close = easeOut(window(t, lockAt - 0.18, lockAt), 3)
		local fk1 = window(t, nearW.foldAt - 0.3, nearW.foldAt)
		local gateBase = CFrame.lookAlong(center + nearW.out * Q_HALF, nearW.out) * CFrame.Angles(rad(88) * fk1 * fk1, 0, 0)
		local gw, gh = 12, 15
		for i, d in gateDoors do
			if d then
				local s = if i == 1 then -1 else 1
				local wdt = gw * 0.5 * close
				if close <= 0.01 or fk1 >= 0.999 then
					d.Transparency = 1
					d.CFrame = PARK
				else
					d.Size = Vector3.new(math.max(0.1, wdt), gh, 0.5)
					d.CFrame = gateBase * CFrame.new(s * (gw * 0.5 - wdt * 0.5), gh * 0.5, -wallDepth(inner / segN) * 0.5 - 0.35)
					d.Transparency = 1 - (1 - window(t, crashAt + 0.3, st.tailUntil))
				end
			end
		end
		if gateSeam then
			gateSeam.Size = Vector3.new(2.6, gh * 1.15, 0.5) -- r1: wider white-hot bar (it carries the lock at Reduced too)
			gateSeam.CFrame = gateBase * CFrame.new(0, gh * 0.55, -wallDepth(inner / segN) * 0.5 - 0.7)
			gateSeam.Transparency = 1 - lockFlash
		end
		stamp(st, "gateLock", gh * lockFlash)
		-- towers: rise in four stages, fall onto the centre at the crash
		local cf0 = window(t, crashAt - 0.45, crashAt)
		local crashFade = window(t, crashAt + 0.35, st.tailUntil)
		for i, tower in towers do
			local g = window(t, tower.riseAt, r0 - 0.35)
			local k = math.min(1, (math.floor(g * 4) + easeOut((g * 4) % 1, 3)) / 4)
			local inward = unitFlat(center - tower.pos, f)
			local base = CFrame.lookAlong(tower.pos, inward)
			local fall = rad(84) * cf0 * cf0
			if nearCamera(tower.pos, 16) then
				tower.tw.place(base, 0, 0, 0, 0)
			else
				tower.tw.place(base, fall, 1 - crashFade ^ 1.3, k, mortarGlow, toCam)
				bestTower = math.max(bestTower, Q_TOWER * k * math.cos(fall) * (1 - crashFade))
			end
			if g > 0 and not tower.rose then
				tower.rose = true
				sburst(st, "CitadelRise", { at = cameraFacing(tower.pos + UP * 14), size = 40, lifetime = 1.2, color = TINT })
			end
			if i == 1 and not st.wallsRose and t >= wallFrom then
				st.wallsRose = true
				for _, wq in wallsQ do
					if not reduced or wq == wallsQ[1] then
						sburst(st, "WallRise", { at = cameraFacing(center + wq.out * Q_HALF + UP * 8), size = 44, lifetime = 1.0, color = TINT })
					end
				end
			end
		end
		stamp(st, "towers", bestTower)
		-- the drawn edge: an umber band at the D-XL edge from the lock
		if edge then
			local on = smooth(window(t, lockAt - 0.3, lockAt)) * (1 - window(t, st.tailUntil - 0.6, st.tailUntil))
			if on > 0.01 then
				edge:SetSize(Vector3.new(2 * fieldR, 0.5, 2 * fieldR))
				edge:PivotTo(CFrame.new(center + UP * 0.15))
				edge:SetTransparency(1 - 0.8 * on)
			else
				hide(edge)
			end
			stamp(st, "fieldEdge", fieldR * on)
		end
		moveLight(faceLight, center + toCam * (Q_HALF + 14) + UP * 22,
			8.0 * smooth(window(t, w0, r0 - 0.3)) * (1 - window(t, at[2], crashAt)) + 1.5 * (1 - crashFade) * (if t >= crashAt then 1 else 0))
		for _, tower in towers do
			moveLight(tower.lamp, tower.pos + toCam * 14 + UP * 30, 9.0 * smooth(window(t, tower.riseAt, r0 - 0.3)) * (1 - window(t, crashAt - 0.45, crashAt)))
		end
		moveLight(light, center + UP * 30 - toCam * 10, 2.5 * lockFlash + 1.0 * smooth(window(t, w0, r0)) * (1 - crashFade)
			+ 3.0 * (1 - window(t, crashAt, crashAt + 0.5)) * (if t >= crashAt then 1 else 0))
		if t >= lockAt and not st.locked then
			st.locked = true
			cue("GatesLock", st, center + nearW.out * Q_HALF)
			sburst(st, "GateSlam", { at = cameraFacing(center + nearW.out * (Q_HALF + 1) + UP * 9), size = 50, lifetime = 0.8, color = TINT })
		end
		if t >= r0 + 0.02 and not st.bellowed then
			st.bellowed = true
			local p = (casterRoot(st) or CFrame.new(st.origin or center)).Position
			cue("Bellow", st, p)
			hornSpark(st, (hornPoint(st) or p) + UP * 1.5, 18, 0.6, TINT_RED)
		end
		if t >= crashAt and not st.crashed then
			st.crashed = true
			cue("TowersFall", st, center)
			sburst(st, "TowerCrash", { at = cameraFacing(center + UP * 6), size = 80, lifetime = 1.3, color = TINT })
			brickDust(st, center + UP * 10, 80, 1.8)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_FLOOR })
			for _, tower in towers do
				local land = tower.pos + unitFlat(center - tower.pos, f) * (Q_TOWER * 0.75)
				if not reduced then
					brickDust(st, land + UP * 3, 34, 1.4)
				end
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, 8, fieldR * 0.95, crashAt, crashAt + 1.2))
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L17.Recent = recent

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
	st.siege = siegeOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L17] " .. tostring(err))
		end
	end
	-- Siege: name the live walls by the server's ids, set this cast's knocks, register the wall it plants.
	if st.siege then
		local ok, err = pcall(function()
			readWalls(st, st.siege)
			if type(st.siege.plant) == "table" then
				plantWall(st, st.siege.plant, if st.slot == "R" then "gate" else "battlement", st.wallHandoff)
			end
		end)
		if not ok then
			noteError(err)
		end
	end
end

-- Hit results (kept for the gate's per-key counts). CastPulse carries a damaging
-- moment's results and CastResolved all of them, so a result is counted once per (enemy, damage) key.
local function onHits(st, targets, fromResolved)
	for _, r in targets or {} do
		if type(r) ~= "table" or r.enemyId == nil then
			continue
		end
		local key = tostring(r.enemyId) .. ":" .. string.format("%.4f", tonumber(r.damage) or 0)
		if fromResolved then
			local seen = st.hitCounts[key] or 0
			if seen > 0 then
				st.hitCounts[key] = seen - 1
				continue
			end
		else
			st.hitCounts[key] = (st.hitCounts[key] or 0) + 1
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
	local st = casts[payload.castId] or recent[payload.castId]
	if kind == "CastVerb" then
		return
	end
	if not st then
		return
	end
	if kind == "CastPulse" then
		table.insert(st.pulses, payload)
		onHits(st, payload.targets, false)
	elseif kind == "CastResolved" then
		st.resolved = true
		onHits(st, payload.targets, true)
		if payload.outcome == "canceled" then
			finishState(st)
		end
	elseif kind == "CastRejected" then
		finishState(st)
	end
end

-- ── Frame step ───────────────────────────────────────────────────────────────────────────────────
local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for i = #walls, 1, -1 do
			dropSegments(walls[i])
			table.remove(walls, i)
		end
		return
	end
	stats.frames += 1
	refreshWarnings()
	local now = serverNow()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		local t = if st.serverClock then serverNow() else clockOf(st.castId)
		st.t = t
		if st.perform and st.kind == "pet" then
			local model = st.model or companionModel(st.userId)
			st.model = model
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion)
				if not ok then
					stats.errors += 1
					stats.lastError = tostring(err)
				end
			end
		end
	end
	applyHidden(petMotions)
	if next(petMotions) then
		local t0 = os.clock()
		for model, motion in petMotions do
			local ok, err = pcall(applyPose, model, motion)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end
		local us = (os.clock() - t0) * 1e6
		L17.Stats.poseMicros += us
		L17.Stats.poseFrames += 1
		L17.Stats.poseMaxMicros = math.max(L17.Stats.poseMaxMicros, us)
	end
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
		local ok, err = pcall(law11Pass, st)
		if not ok then
			noteError(err)
		end
		-- Ends on the cast clock only (batch 1, G19): a Director hold pauses st.t, so a frozen gate hold keeps every layer.
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	-- Planted walls (the Siege hook): drawn on server time by the wall registry, law 11 inside.
	if #walls > 0 then
		local ws = wallState()
		ws.quality = if player and player:GetAttribute("ReducedEffects") == true then "Reduced" else "Full"
		local ok, err = pcall(stepWalls, now)
		if not ok then
			noteError(err)
		end
	end
	if not L17.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L17.Start()
	if started then
		return
	end
	started = true
	L17.connections = {}
	RunService:BindToRenderStep("L17SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
			local ms = (os.clock() - t0) * 1000
			stats.busyFrames = (stats.busyFrames or 0) + 1
			stats.busyMs = (stats.busyMs or 0) + ms
			stats.peakMs = math.max(stats.peakMs or 0, ms)
		end
		if not ok then
			stats.errors += 1
			stats.lastError = tostring(err)
		end
	end)
	task.spawn(function()
		local net = ReplicatedStorage:WaitForChild("EchowingNet", math.huge)
		local remote = net and net:WaitForChild("CastFX", math.huge)
		if not remote or L17.stopped then
			return
		end
		L17.connections[#L17.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" } }
		if Species then
			for _, effect in SPECIES_EFFECTS do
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

function L17.Debug()
	local live = {}
	for id, st in casts do
		local budget = nil
		if Flip and Flip.Budget then
			local ok, b = pcall(Flip.Budget, id)
			budget = ok and b or nil
		end
		local meshCount = 0
		for _ in st.meshes do
			meshCount += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			flipBudget = budget, meshes = meshCount, own = st.ownCount })
	end
	return { stats = stats, pose = L17.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L17 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L17.WaitFreeze(slot, field, offset, kind, timeout)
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
		L17.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L17.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L17.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L17.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L17.Thaw()
	L17.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L17.Stop()
	L17.stopped = true
	RunService:UnbindFromRenderStep("L17SpeciesLayers")
	for _, c in L17.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	if ashSky then
		endSky(ashSky)
	end
	for model in hiddenModels do
		setHidden(model, false)
	end
end

function L17.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L17.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L17StudioBridge")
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

function L17.LayerLog(castId)
	if castId then
		return layerLogs[castId]
	end
	local out = {}
	for _, id in layerOrder do
		table.insert(out, layerLogs[id])
	end
	return out
end

-- Studio probe: play one species bake at a point and report the handle.
function L17.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L17 atlas bodies with a full cast pose (the re-pose is per L17 body only).
function L17.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 14, 0, 300))
		m.Parent = getFolder()
		models[i] = m
	end
	local total, peak = 0, 0
	for f = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = {}
			spread(motion, 20, 70, 1)
			pose(motion, "spine", rot(18, 12, 0), 1)
			pose(motion, "head", rot(-14, 0, 0), 1)
			pose(motion, "legR", rot(70, 10, 0), 1)
			pose(motion, "legL", rot(-30, 0, 0), 1)
			pose(motion, "tail", rot(20, -10, 0), 1)
			lift(motion, 1.4, 1)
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

L17.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L17StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L17StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L17[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L17.Start()

return L17
