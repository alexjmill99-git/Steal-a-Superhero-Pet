--!nonstrict
-- L18 Goldchirr species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-l18-1201).
--
-- Kit: Shared.Pets.AbilityKits.L18 (roster-4 "L18 Goldchirr": golden touch, Tier 3, Rapid). This module draws what is
-- specific to the species on top of the Cast Director's shared spectacle stack: gold-leaf shimmer fronts, gilt shards,
-- the stamped wing blade, the gilding wall, the gold vein with its nuggets and ingots, the coin fountain and its fan of
-- coins, the petal ripple, the gold statues on gilded enemies, and the Treasury set piece (amber sky, gold floor sheet,
-- the vault door, the pour and the coin mountain). Hero meshes come from VfxMeshPool, cast geometry (coins, ingots,
-- statues, the vault and the mountain) is built here from pooled own parts, the Niagara layers play through
-- AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.L18GoldchirrNiagara,
-- registered as AbilityLibrary.Goldchirr), and the pet performance re-poses the AtlasPetRig cicada.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L18 only draws hand-side gold leaf there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L18". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Hook (server op `stage` key "Gild", plus markBonus): Mark CastVerb targets with phase = "stage" and key = "Gild" carry
-- each enemy's gilding (stage 1: gold creeping up the body; stage 2: a gold statue); a hit result with weakPoint = true
-- is a statue breaking, drawn as a burst of coins (visual only: no currency, owner decision pending).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the hand / CastOrigin layers follow the caster socket every frame; released fronts, coins and
-- eruptions leave it at release and land at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L18.Debug(), L18.WaitFreeze(...), L18.FreezeAt(...), L18.Thaw(), L18.LayerLog(), L18.Bench(n, frames),
-- L18.Stats (poseMicros / poseFrames / poseMaxMicros, S13's convention for the gate's re-pose cost).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L18 = {}

local KIT_ID = "L18"
local LIB = "Goldchirr" -- species Niagara library (L18GoldchirrNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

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
local Species = nil -- the species bakes (L18GoldchirrNiagara), registered as AbilityLibrary.Goldchirr
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L18GoldchirrNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib[LIB] = lib[LIB] or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(255, 248, 226) -- kit core: warm white-gold
local GOLD = Color3.fromRGB(255, 196, 46) -- kit saturated: bright gold
local GOLD_DEEP = Color3.fromRGB(214, 146, 24) -- shaded gold (metal faces, coin rims)
local PALE = Color3.fromRGB(255, 228, 140) -- kit accent (Tier 3 third hue): pale polished gold
local AMBER = Color3.fromRGB(232, 124, 30) -- kit complement: rich amber (the Q sky, vault glow)
local UMBER = Color3.fromRGB(66, 40, 18) -- kit dark: deep umber (alpha haze, outline shells, vault iron)
local UMBER_LIFT = Color3.fromRGB(92, 58, 28) -- umber lifted a touch so iron detail reads
local TINT = { emissive = GOLD, core = CORE, dark = UMBER }
local TINT_AMBER = { emissive = AMBER, core = CORE, dark = UMBER }

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, statues = 0, breaks = 0, gilds = 0 }
L18.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; L18/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L18.SetAudioHook(fn)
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

-- A species bake from the species library (L18GoldchirrNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L18BeamAnchors"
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

-- ── Own cast geometry (coins, ingots, statues, the vault, the mountain): pooled plain parts ─────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("L18Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L18Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

-- G09 retrofit (10 Dec): the G06/G07 kit stand-in for own() parts.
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
	p.Shape = if shape == "Gold" then Enum.PartType.Block else Enum.PartType[shape]
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p:SetAttribute("L18Shape", shape)
	if shape == "Gold" then
		-- The F4 GoldLeaf tile (4 studs a tile), tinted with the part colour; a Texture ignores Part.Transparency.
		local texs = {}
		for _, face in Enum.NormalId:GetEnumItems() do
			local tx = Instance.new("Texture")
			tx.Texture = "rbxassetid://113186699228128"
			tx.Face = face
			tx.StudsPerTileU, tx.StudsPerTileV = 4, 4
			tx.Parent = p
			table.insert(texs, tx)
		end
		local function sync()
			local want = 1 - (1 - p.Transparency) ^ 2
			for _, tx in texs do
				tx.Transparency = want
				tx.Color3 = p.Color
			end
		end
		p:GetPropertyChangedSignal("Transparency"):Connect(sync)
		p:GetPropertyChangedSignal("Color"):Connect(sync)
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
		p:Release() -- a pooled kit stand-in (G09 retrofit)
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L18Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size, kit?, outline?): a part for this cast, released at End. With `kit` (G09
-- retrofit) it is a pooled kit mesh stand-in on the cast's own pool id (a plain part if the pool refuses); kit = "gold"
-- is a block under the GoldLeaf texture. `outline` asks the umber hull on a brick mesh (vault plates only).
local function own(st, shape, color, material, size, kitName, outline)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kitName and kitName ~= "gold" then
		st.kitPool = st.kitPool or (tostring(st.castId) .. "#kit")
		local kp = kitPart({ name = "L18Kit", shape = Enum.PartType[shape], size = size or Vector3.one, color = color or GOLD,
			material = material or Enum.Material.SmoothPlastic, kit = kitName }, st.kitPool, if outline then UMBER else nil)
		if kp then
			kp.Transparency = 1
			st.ownCount += 1
			table.insert(st.own, kp)
			return kp
		end
	end
	if kitName == "gold" then
		shape = "Gold"
	end
	local p = newOwn(shape)
	p.Color = color or GOLD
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
local COIN = Vector3.new(0.45, 4, 4)
local function coinPart(st, scale, hot)
	return own(st, "Cylinder", if hot then PALE else GOLD, if hot then Enum.Material.Neon else Enum.Material.Metal, COIN * (scale or 1), "Coin")
end

-- ── Law 11: inside a live enemy warning, species parts keep 35% opacity ─────────────────────────────────────────
-- S13's per-part pass (batch 1): every frame, after the elements have posed this cast, each pooled mesh and own part whose
-- bottom is below floor + LAW11_LOW keeps at most GroundReaction's warning opacity, tested at its column no lower than
-- the floor (B7). The element sets the unfaded value each frame; a part its element left alone gets it back first.
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" })

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if not Ground or not Ground.WarningFactor then
		return 1
	end
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = if bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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
	local f = if part.Transparency < 1 and bottomOf(part) < floorY + LAW11_LOW then law11Factor(part.Position, floorY) else 1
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

-- ── Cast performance: the AtlasPetRig cicada ─────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group; positive yaw turns it left; positive roll lifts a right wing's tip (negative lifts the left's).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", abdomen = "Tail", emitter = "Emitter",
	wingL = "WingL", wingR = "WingR",
	foreL = "ForeL", foreR = "ForeR", midL = "MidL", midR = "MidR", hindL = "HindL", hindR = "HindR",
})
L18.CHANNEL = CHANNEL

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

-- ── Skinned plan rig (rebuilt L18: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Head", 1 } },
	abdomen = { { "Abdomen", 0.6 }, { "AbdomenTip", 0.5 } },
	wingL = { { "WingL", 1 } },
	wingR = { { "WingR", 1 } },
	foreL = { { "ArmL", 1 }, { "ForearmL", -0.35 } },
	foreR = { { "ArmR", 1 }, { "ForearmR", -0.35 } },
	midL = { { "MidL", 1 }, { "MidLowerL", -0.35 } },
	midR = { { "MidR", 1 }, { "MidLowerR", -0.35 } },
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
	local species = model:GetAttribute("SpeciesId") or "L18"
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
	L18.BoneRig = rig -- Studio check: L18.BoneRig.map / .swap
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


local function poseAdd(motion, name, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

-- Channel-keyed pose: pose(motion, "wingR", rot(...), w).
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

-- Wing buzz: both wings flutter about the body's long axis at `hz` (the tymbal note made visible), `amp` degrees.
local function buzz(motion, t, amp, w, hz)
	if w <= 0.001 then
		return
	end
	local s = math.sin(t * 2 * math.pi * (hz or 13))
	pose(motion, "wingR", rot(0, 0, amp * s), w)
	pose(motion, "wingL", rot(0, 0, -amp * s), w)
end

-- Wings spread forward-outward (yaw) and raised (roll), w = 0..1.
local function spread(motion, yaw, raise, w)
	pose(motion, "wingR", rot(0, yaw, raise), w)
	pose(motion, "wingL", rot(0, -yaw, -raise), w)
end

-- Tymbal pump: the abdomen contracts and the body shivers (every buzz).
local function pump(motion, t, w)
	if w <= 0.001 then
		return
	end
	local s = math.sin(t * 2 * math.pi * 9)
	pose(motion, "abdomen", rot(6 * s, 0, 0), w)
end

local function legsBrace(motion, w)
	for _, side in { "L", "R" } do
		local sign = if side == "R" then 1 else -1
		pose(motion, "fore" .. side, rot(-10, 0, sign * 8), w)
		pose(motion, "mid" .. side, rot(0, 0, sign * 10), w)
		pose(motion, "hind" .. side, rot(10, 0, sign * 8), w)
	end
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
-- Floor plating: thin gold slats laid across a fan, a lane or a disc that light up as the front passes and stay plated
-- for `hold` seconds, then fade (the roster's "plated gold for a second"). spec = { kind = "fan"|"lane"|"disc", origin,
-- dir, radius, angle, length, width, t0, t1 (front travel), hold, count }
local function plating(st, spec)
	local slats = {}
	local count = spec.count or (if st.quality == "Reduced" then 5 else 9)
	local right = rightOf(spec.dir)
	for i = 1, count do
		local s = own(st, "Block", if i % 3 == 0 then PALE else GOLD, Enum.Material.Foil, Vector3.new(1, 0.14, 1))
		if s then
			table.insert(slats, { part = s, k = (i - 0.5) / count })
		end
	end
	return function(t)
		local travel = window(t, spec.t0, spec.t1)
		local fade = window(t, spec.t1 + (spec.hold or 1), spec.t1 + (spec.hold or 1) + 0.35)
		for _, slat in slats do
			local p = slat.part
			local reach = if spec.kind == "lane" then spec.length * travel else (spec.radius or 10) * travel
			if t < spec.t0 or reach < 0.5 then
				p.Transparency = 1
				continue
			end
			local alpha = (spec.alpha or 0.12) + (1 - (spec.alpha or 0.12)) * fade
			if spec.kind == "fan" then
				local a = rad((slat.k - 0.5) * (spec.angle or 120))
				local ray = (spec.dir * math.cos(a) + right * math.sin(a)).Unit
				local w = 2 * reach * math.sin(rad((spec.angle or 120) / count) * 0.5) + 0.4
				p.Size = Vector3.new(math.max(0.4, w), 0.14, math.max(0.5, reach))
				p.CFrame = CFrame.lookAlong(spec.origin + ray * reach * 0.5 + UP * 0.08, ray)
			elseif spec.kind == "lane" then
				local w = spec.width / count
				local x = (slat.k - 0.5) * spec.width
				p.Size = Vector3.new(math.max(0.4, w * 0.92), 0.14, math.max(0.5, reach))
				p.CFrame = CFrame.lookAlong(spec.origin + right * x + spec.dir * reach * 0.5 + UP * 0.08, spec.dir)
			else -- disc: radial slats
				local a = slat.k * 2 * math.pi
				local ray = (spec.dir * math.cos(a) + right * math.sin(a)).Unit
				local w = 2 * reach * math.sin(math.pi / count) + 0.4
				p.Size = Vector3.new(math.max(0.4, w), 0.14, math.max(0.5, reach))
				p.CFrame = CFrame.lookAlong(spec.origin + ray * reach * 0.5 + UP * 0.08, ray)
			end
			p.Transparency = alpha
		end
		stamp(st, "plating", (1 - fade) * travel)
		return t < spec.t1 + (spec.hold or 1) + 0.4
	end
end

-- Hand / back flare at release: a pale gold flare and leaf off the emitting socket (avatar hand or pet back).
local function sourceFlare(st, size)
	local at = sourcePoint(st)
	if at then
		burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(at), size = size or 5, lifetime = 0.25, brightness = 2 })
		if st.quality == "Full" then
			sburst(st, "GildShimmer", { at = cameraFacing(at - UP * 1), size = (size or 5) * 1.6, lifetime = 0.6 })
		end
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- Phase weights: load over the wind-up, strike through release, recover after.
local function swingWeights(t, w0, r, ext, rec)
	local lead = math.min(0.12, (r - w0) * 0.4)
	local load = smooth(window(t, w0, r - lead))
	local strike = smooth(window(t, r - lead, r + ext))
	local recover = smooth(window(t, r + ext, r + ext + rec))
	return load * (1 - strike), strike * (1 - recover), recover
end

-- M1 beat 1 · Buzz front (WAVE F-S): a curved gold-leaf shimmer front 10 tall flies across the short fan and plates it.
local function beatFront(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local reach = fp.radius or 21.6
	local width = 2 * reach * math.sin(rad((fp.angle or 120) * 0.5))
	local travelEnd = st.contactAt + math.max(0.12, sweepOf(st))
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.24)
	local outer = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(8, 4, 3) })
	local inner = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(6, 3, 2) })
	local leaf = mesh(st, "WaveCurl", { material = Enum.Material.Foil, color = GOLD_DEEP, outline = true, outlineColor = UMBER, size = Vector3.new(8, 4, 4) })
	addLayer(st, plating(st, { kind = "fan", origin = origin, dir = dir, radius = reach * 0.97, angle = fp.angle or 120, t0 = st.releaseAt, t1 = travelEnd, hold = 1.0 }))
	local flared = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not flared then
			flared = true
			sourceFlare(st, 5)
			cue("BuzzFront", st, origin)
		end
		if t < st.releaseAt then
			hide(outer)
			hide(inner)
			hide(leaf)
			return true
		end
		local k = easeOut(window(t, st.releaseAt, travelEnd), 2.0)
		local fade = clamp01((t - travelEnd) / math.max(0.05, fadeEnd - travelEnd))
		local dist = 2.5 + (reach - 3) * k
		local chord = math.max(6, width * (0.35 + 0.65 * k) * (dist / reach) ^ 0.4)
		local h = 10 * (0.6 + 0.4 * smooth(k * 2)) * (1 - 0.3 * fade)
		local depth = math.max(2.6, dist * 0.28)
		local base = CFrame.lookAlong(origin + dir * dist + UP * 0.1, dir)
		local pivot = base * CFrame.new(0, 0, depth * 0.9)
		if outer then
			outer:SetSize(Vector3.new(chord, h, depth))
			outer:PivotTo(pivot)
			outer:SetTransparency(math.clamp(0.08 + fade * 1.1, 0, 1))
		end
		if inner then
			inner:SetSize(Vector3.new(chord * 0.8, h * 0.66, depth * 0.62))
			inner:PivotTo(pivot * CFrame.new(0, 0, -depth * 0.14))
			inner:SetTransparency(math.clamp(0.15 + fade * 1.2, 0, 1))
		end
		if leaf then
			-- gold leaf peeling back off the crest: a curl of foil behind the front, the dark lip under it
			leaf:SetSize(Vector3.new(chord * 0.92, h * 0.55, depth * 0.9))
			leaf:PivotTo(base * CFrame.new(0, 0, depth * 1.4) * rot(0, 180, 0))
			leaf:SetTransparency(math.clamp(0.05 + fade * 1.1, 0, 1))
		end
		stamp(st, "front", chord * h * (1 - fade))
		if not st.frontLeaf and t >= st.releaseAt + 0.03 then
			st.frontLeaf = true
			sburst(st, "GildShimmer", { at = function()
				return cameraFacing((base * CFrame.new(0, 0, 0)).Position)
			end, size = math.max(16, chord * 0.9), lifetime = 0.7 })
		end
		return t < fadeEnd + 0.05
	end)
end

-- M1 beat 2 · Gilt crown (ERUPT D-S at the target): eight gilded shards erupt 9 tall in a ring and lean outward.
local function beatCrown(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 12.8
	local n = if st.quality == "Reduced" then 5 else 8
	local shards = {}
	for i = 1, n do
		local hot = i % 2 == 0
		shards[i] = mesh(st, "Shard", { material = if hot then Enum.Material.Neon else Enum.Material.Foil, color = if hot then PALE else GOLD,
			outline = not hot, outlineColor = UMBER, size = Vector3.new(1.6, 9, 1.6) })
	end
	local core = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.4, 10, 1.4) })
	addLayer(st, plating(st, { kind = "disc", origin = origin, dir = dir, radius = radius * 0.95, t0 = st.contactAt - 0.04, t1 = st.contactAt + 0.12, hold = 1.0, count = if st.quality == "Reduced" then 6 else 10 }))
	local popped = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not st.flared then
			st.flared = true
			sourceFlare(st, 4.5)
		end
		if t >= st.contactAt - 0.02 and not popped then
			popped = true
			cue("GiltCrown", st, origin)
			sburst(st, "GildShimmer", { at = cameraFacing(origin), size = 26, lifetime = 0.8 })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + UP * 0.2), size = radius * 2, lifetime = 0.5, color = TINT })
		end
		local rise = easeOut(window(t, st.contactAt - 0.03, st.contactAt + 0.1), 2.2)
		local fade = window(t, st.contactAt + 0.3, st.tailUntil)
		for i, h in shards do
			if h then
				if rise <= 0 then
					h:SetTransparency(1)
				else
					local a = (i - 1) / n * 2 * math.pi + 0.3
					local ray = dir * math.cos(a) + right * math.sin(a)
					local r = radius * (0.3 + 0.18 * (i % 3)) * (0.6 + 0.4 * rise)
					local tall = (if i % 2 == 0 then 9 else 7.5) * rise * (1 - 0.5 * fade)
					h:SetSize(Vector3.new(1.6 + 0.4 * (i % 2), tall, 1.6))
					local base = CFrame.lookAlong(origin + ray * r, ray)
					h:PivotTo(base * rot(-(18 + 10 * (i % 3)) * rise, 0, 0) * CFrame.new(0, tall * 0.5 - 0.4, 0))
					h:SetTransparency(math.clamp(fade * 1.1, 0, 1))
				end
			end
		end
		if core then
			if rise <= 0 then
				core:SetTransparency(1)
			else
				local tall = 10 * rise * (1 - 0.7 * fade)
				core:SetSize(Vector3.new(1.4, tall, 1.4))
				core:PivotTo(CFrame.new(origin))
				core:SetTransparency(math.clamp(fade * 1.4, 0, 1))
			end
		end
		stamp(st, "crown", rise * (1 - fade) * 9)
		return t < st.tailUntil + 0.05
	end)
end

-- M1 beat 3 · Wing stamp (STAMP L-S): a spectral gold wing 12 tall rises at the lane's start and chops down along it.
local function beatStamp(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length, width = fp.length or 40, fp.width or 12.8
	local hinge = origin + dir * 2.5
	local n = if st.quality == "Reduced" then 2 else 3
	local feathers, cores = {}, {}
	for i = 1, n do
		feathers[i] = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(4.2, 12, 1.1) })
		if i == 2 or n == 2 then
			cores[i] = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.6, 9.5, 0.9) })
		end
	end
	addLayer(st, plating(st, { kind = "lane", origin = origin + dir * 1.5, dir = dir, length = length * 0.97, width = width * 0.92, t0 = st.contactAt - 0.03, t1 = st.contactAt + 0.14, hold = 1.0, count = if st.quality == "Reduced" then 4 else 7 }))
	local slammed = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not st.flared then
			st.flared = true
			sourceFlare(st, 5)
		end
		-- 0..1 rise over the wind-up, then the chop: upright (0 deg) to lying down the lane (82 deg) through release.
		local rise = easeOut(window(t, st.windupAt + 0.02, st.releaseAt - 0.02), 2)
		local chop = smooth(window(t, st.releaseAt - 0.03, st.contactAt + 0.02)) ^ 1.6
		local fade = window(t, st.contactAt + 0.18, st.tailUntil)
		local angle = -82 * chop
		for i, h in feathers do
			if h then
				local spreadDeg = (i - (n + 1) / 2) * 16
				local cf = CFrame.lookAlong(hinge, dir) * rot(angle, 0, 0) * rot(0, 0, -spreadDeg)
				h:SetSize(Vector3.new(4.2, 12 * (0.5 + 0.5 * rise), 1.1))
				h:PivotTo(cf * rot(0, 180, 0))
				h:SetTransparency(if rise <= 0.02 then 1 else math.clamp(0.1 + fade * 1.1, 0, 1))
			end
			local c = cores[i]
			if c then
				local cf = CFrame.lookAlong(hinge, dir) * rot(angle, 0, 0)
				c:SetSize(Vector3.new(2.6, 9.5 * (0.5 + 0.5 * rise), 0.9))
				c:PivotTo(cf * rot(0, 180, 0) * CFrame.new(0, 0, -0.3))
				c:SetTransparency(if rise <= 0.02 then 1 else math.clamp(0.2 + fade * 1.3, 0, 1))
			end
		end
		stamp(st, "wing", 12 * math.cos(rad(-angle)) * rise * (1 - fade))
		if t >= st.contactAt - 0.01 and not slammed then
			slammed = true
			cue("WingStamp", st, origin + dir * 8)
			for k = 1, if st.quality == "Reduced" then 1 else 2 do
				local at = origin + dir * (length * (0.25 + 0.4 * (k - 1)))
				sburst(st, "GildShimmer", { at = cameraFacing(at), size = 24, lifetime = 0.75 })
			end
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(origin + dir * 9), size = 18, lifetime = 0.6, color = { dark = UMBER, emissive = GOLD, core = CORE } })
		end
		return t < st.tailUntil + 0.05
	end)
end

-- M1 beat 4 (finisher) · Gilding wall (WALL F-M): a solid gold-plated shimmer front 13 tall rises at the caster and rolls
-- across the wide fan, standing across the view, plating the floor behind it; a white-hot lit edge runs along its crest.
-- (Lead review r5: the earlier translucent pane band washed the frame; this is one solid front sized for 0.2-0.3 cover.)
local function beatWall(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local reach = fp.radius or 28.8
	local angle = fp.angle or 140
	local travelEnd = st.contactAt + math.max(0.15, sweepOf(st))
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.3)
	local body = mesh(st, "WaveFront", { material = Enum.Material.SmoothPlastic, color = GOLD, outline = true, outlineColor = UMBER, size = Vector3.new(8, 4, 3) })
	local edge = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(8, 1, 1) })
	local rim = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(8, 1, 1) })
	addLayer(st, plating(st, { kind = "fan", origin = origin, dir = dir, radius = reach * 0.97, angle = angle, t0 = st.contactAt - 0.02, t1 = travelEnd, hold = 1.0, alpha = 0.5 }))
	local released = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 7)
			cue("GildWall", st, origin)
		end
		local rise = easeOut(window(t, st.releaseAt - 0.12, st.contactAt + 0.02), 2)
		local k = easeOut(window(t, st.contactAt, travelEnd), 1.6)
		local fade = clamp01((t - travelEnd) / math.max(0.05, fadeEnd - travelEnd))
		local r = 3 + (reach - 4) * k
		local h = 16 * rise * (1 - 0.3 * fade)
		local chord = math.clamp(2 * r * math.sin(rad(angle * 0.5)) * 0.95, 6, 52)
		local depth = math.max(2.5, r * 0.22)
		local base = CFrame.lookAlong(origin + dir * r + UP * 0.1, dir)
		local pivot = base * CFrame.new(0, 0, depth * 0.9)
		local shown = rise > 0.02
		if body then
			if not shown then
				body:SetTransparency(1)
			else
				body:SetSize(Vector3.new(chord, math.max(0.5, h), depth))
				body:PivotTo(pivot)
				body:SetTransparency(math.clamp(fade * 1.1, 0, 1))
			end
		end
		if edge then
			if not shown then
				edge:SetTransparency(1)
			else
				-- the lit crest: a thin white-hot band riding the front's top edge
				edge:SetSize(Vector3.new(chord * 0.97, math.max(0.3, h * 0.16), depth * 0.5))
				edge:PivotTo(pivot * CFrame.new(0, h * 0.84, -depth * 0.32))
				edge:SetTransparency(math.clamp(fade * 1.3, 0, 1))
			end
		end
		if rim then
			if not shown then
				rim:SetTransparency(1)
			else
				-- a pale gold lip at the foot where the plating peels up into the front
				rim:SetSize(Vector3.new(chord * 1.02, math.max(0.3, h * 0.12), depth * 1.05))
				rim:PivotTo(pivot)
				rim:SetTransparency(math.clamp(0.1 + fade * 1.2, 0, 1))
			end
		end
		stamp(st, "wall", h * chord * (1 - fade))
		if not st.wallLeaf and t >= st.contactAt + 0.04 then
			st.wallLeaf = true
			sburst(st, "GildShimmer", { at = cameraFacing(origin + dir * reach * 0.6), size = 26, lifetime = 0.8 })
		end
		return t < fadeEnd + 0.05
	end)
end

function Moves.M1(st)
	local beat = st.beat or 1
	if beat == 1 then
		beatFront(st)
	elseif beat == 2 then
		beatCrown(st)
	elseif beat == 3 then
		beatStamp(st)
	else
		beatWall(st)
	end
	-- Performance: every beat is a wing buzz; the head and abdomen pick the beat.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.12, 0.2)
		local active = math.max(load, strike)
		buzz(motion, t, if st.finisher then 34 else 24, active, 15)
		pump(motion, t, active)
		if beat == 1 then
			pose(motion, "head", rot(8, 0, 0), load)
			pose(motion, "head", rot(-10, 0, 0), strike)
			spread(motion, 14, 6, strike)
		elseif beat == 2 then
			pose(motion, "spine", rot(14, 0, 0), load)
			pose(motion, "spine", rot(-8, 0, 0), strike)
			lift(motion, 0.8, load)
		elseif beat == 3 then
			-- the right wing rises, then chops down with the stamped blade
			pose(motion, "wingR", rot(0, 18, 46), load)
			pose(motion, "wingR", rot(-24, 10, -18), strike)
			pose(motion, "head", rot(-8, -10, 0), strike)
		else
			spread(motion, 26, 24, load)
			spread(motion, 34, -6, strike)
			pose(motion, "spine", rot(16, 0, 0), load)
			pose(motion, "spine", rot(-10, 0, 0), strike)
			lift(motion, 1.2, load)
			legsBrace(motion, strike)
		end
	end
end

-- E · Gold rush (FISSURE L-L): a molten gold vein races down the whole lane in 0.12 s and erupts as it goes into two rows
-- of nugget-and-ingot lodes 22 tall flanking it (read in perspective down the lane), under a 26-tall lode crest riding the
-- front; the vein bursts at the lane's end in a geyser of molten gold (Tier 2+ second set piece). Lead review r5: the
-- eruption peaks within 0.1 s of release along the lane's length, not as one burst at the caster.
function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length, width = fp.length or 95, fp.width or 26
	local sweep = math.max(0.08, sweepOf(st))
	local travelEnd = st.contactAt + sweep
	local fadeEnd = st.tailUntil
	local reduced = st.quality == "Reduced"
	local half = width * 0.5
	-- The vein: a glowing gold crack web with a white-hot core line and an umber lip, growing from 4 studs to the end.
	local vein = mesh(st, "CrackPlane", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(6, 10, 0.4) })
	local veinCore = own(st, "Block", CORE, Enum.Material.Neon, Vector3.new(1.1, 0.3, 1))
	local veinRim = own(st, "Block", UMBER, Enum.Material.SmoothPlastic, Vector3.new(7, 0.18, 1))
	-- Lodes: alternating sides down the whole lane, each an ingot stack (gold block, pale ingot on top) wrapped in a
	-- nugget cluster with a white-hot spike, 20-23 tall (the roster's 22).
	local spots = {}
	local count = if reduced then 7 else 12
	for i = 1, count do
		local d = 10 + (length - 16) * (i - 1) / (count - 1)
		local side = (if i % 2 == 0 then 1 else -1) * math.min(half - 4.8, 5.8 + 2.4 * hash(i * 3.3)) -- lodes stay inside the lane
		local spot = { d = d, side = side, tall = 20 + 3 * hash(i * 7.1), parts = {}, seed = hash(i * 1.9) }
		spot.parts[1] = own(st, "Block", GOLD, Enum.Material.SmoothPlastic, Vector3.new(6, 1, 4.2), "gold")
		spot.parts[2] = own(st, "Block", PALE, Enum.Material.SmoothPlastic, Vector3.new(3.2, 1.4, 2.2), "gold")
		spot.nugget = mesh(st, "BrickChunk", { material = Enum.Material.SmoothPlastic, color = GOLD_DEEP, outline = true, outlineColor = UMBER, size = Vector3.new(10, 6.4, 6.6) })
		spot.spike = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.6, 6, 1.6) })
		spots[i] = spot
	end
	-- The lode crest riding the vein's front: a gold spike cluster 26 tall with a white-hot core.
	local crest = mesh(st, "SpikeCluster", { material = Enum.Material.SmoothPlastic, color = GOLD, outline = true, outlineColor = UMBER, size = Vector3.new(16, 26, 12) })
	local crestCore = mesh(st, "SpikeCluster", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(9, 20, 7) })
	local geyser = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(14, 28, 14) })
	local geyserCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(5, 26, 5) })
	local flared, burstEnd = false, false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not flared then
			flared = true
			sourceFlare(st, 7)
			cue("GoldRush", st, origin)
			burst(st, "Impact", "FissureLine", { at = CFrame.new(origin + dir * 6 + UP * 0.2), size = 30, lifetime = 0.9, direction = dir, color = TINT })
		end
		-- the vein starts at release and races the whole lane with the server front
		local k = window(t, st.releaseAt, travelEnd)
		local front = 4 + (length - 4) * easeOut(k, 1.3)
		local fade = window(t, travelEnd + 0.5, fadeEnd)
		local shown = t >= st.releaseAt
		local mid = origin + dir * (front * 0.5 + 2)
		if vein then
			if not shown then
				vein:SetTransparency(1)
			else
				-- CrackPlane is a web in the XY plane: laid flat (-90 deg about X) its length runs down the lane
				-- the mesh pivot sits 0.106 of its length off centre (along the lane once laid flat): place the box centre,
				-- not the pivot, so the web ends at the front (law 10)
				local veinLen = math.max(1, front - 4)
				local centre = origin + dir * (4 + veinLen * 0.5)
				vein:SetSize(Vector3.new(6, veinLen, 0.4))
				vein:PivotTo(CFrame.lookAlong(centre + dir * (0.106 * veinLen) + UP * 0.12, dir) * rot(-90, 0, 0))
				vein:SetTransparency(math.clamp(0.05 + fade * 1.05, 0, 1))
			end
		end
		if veinCore then
			veinCore.Size = Vector3.new(1.1, 0.36, math.max(1, front - 4))
			veinCore.CFrame = CFrame.lookAlong(mid + UP * 0.3, dir)
			veinCore.Transparency = if shown then math.clamp(fade * 1.2, 0, 1) else 1
		end
		if veinRim then
			veinRim.Size = Vector3.new(7.5, 0.16, math.max(1, front - 3))
			veinRim.CFrame = CFrame.lookAlong(mid + UP * 0.06, dir)
			veinRim.Transparency = if shown then math.clamp(0.35 + fade, 0, 1) else 1
		end
		stamp(st, "vein", if shown then front * (1 - fade) else 0)
		-- each lode erupts the moment the front reaches it (0.07 s rise), holds, and sinks back through the tail
		for i, spot in spots do
			-- (lead r5: peak within 0.1 s of release) the art leads the 0.04 s travel by a few frames; the sweep order holds
			local at0 = st.releaseAt + sweep * clamp01((spot.d - 4) / (length - 4))
			local up = easeOut(window(t, at0, at0 + 0.05), 2.4)
			local sink = smooth(window(t, at0 + 0.7 + 0.04 * i, fadeEnd))
			local hgt = spot.tall * up * (1 - 0.85 * sink)
			local base = origin + dir * spot.d + right * spot.side
			local lean = CFrame.lookAlong(base, dir) * rot(0, 0, -math.sign(spot.side) * 7)
			local visible = up > 0.01
			if visible and not spot.burst then
				spot.burst = true
				if not reduced or i % 2 == 1 then
					sburst(st, "NuggetBurst", { at = cameraFacing(base), size = if Species then 46 else 26, lifetime = 1.0 })
				end
			end
			local colH = math.max(0.5, hgt * 0.62)
			local p1, p2 = spot.parts[1], spot.parts[2]
			if p1 then
				p1.Size = Vector3.new(6, colH, 4.2)
				p1.CFrame = lean * CFrame.new(0, colH * 0.5, 0)
				p1.Transparency = if visible then math.clamp(sink * 1.2, 0, 1) else 1
			end
			if p2 then
				p2.CFrame = lean * CFrame.new(0, colH + 0.7, 0) * rot(0, 25 + 40 * spot.seed, 5)
				p2.Transparency = if visible then math.clamp(sink * 1.2, 0, 1) else 1
			end
			if spot.nugget then
				if not visible then
					spot.nugget:SetTransparency(1)
				else
					spot.nugget:SetSize(Vector3.new(10, math.max(0.5, hgt * 0.34), 6.6))
					spot.nugget:PivotTo(lean * CFrame.new(0, colH * 0.35, 0) * rot(0, 40 * i, 0))
					spot.nugget:SetTransparency(math.clamp(sink * 1.2, 0, 1))
				end
			end
			if spot.spike then
				if not visible then
					spot.spike:SetTransparency(1)
				else
					spot.spike:SetSize(Vector3.new(1.6, math.max(0.5, hgt), 1.6))
					spot.spike:PivotTo(lean * CFrame.new(-math.sign(spot.side) * 1.4, 0, 0.6) * rot(0, 0, math.sign(spot.side) * 6))
					spot.spike:SetTransparency(math.clamp(0.05 + sink * 1.3, 0, 1))
				end
			end
		end
		-- the lode crest rides the front from release, 26 tall, and drops into the end burst
		local crestUp = easeOut(window(t, st.releaseAt - 0.02, st.releaseAt + 0.06), 2)
		local crestGone = window(t, travelEnd + 0.05, travelEnd + 0.35)
		local crestH = 26 * crestUp * (1 - crestGone)
		local crestBase = CFrame.lookAlong(origin + dir * math.max(8, front - 2), dir)
		if crest then
			if crestH < 0.4 then
				crest:SetTransparency(1)
			else
				crest:SetSize(Vector3.new(16, crestH, 12))
				crest:PivotTo(crestBase * rot(-8, 0, 0))
				crest:SetTransparency(math.clamp(crestGone * 1.2, 0, 1))
			end
		end
		if crestCore then
			if crestH < 0.4 then
				crestCore:SetTransparency(1)
			else
				crestCore:SetSize(Vector3.new(9, crestH * 0.8, 7))
				crestCore:PivotTo(crestBase * rot(-8, 0, 0) * CFrame.new(0, 0, -0.6))
				crestCore:SetTransparency(math.clamp(0.1 + crestGone * 1.3, 0, 1))
			end
		end
		stamp(st, "crest", crestH)
		-- the end geyser
		local gUp = easeOut(window(t, travelEnd - 0.02, travelEnd + 0.16), 2.2)
		local gFade = window(t, travelEnd + 0.6, fadeEnd)
		local gAt = CFrame.new(origin + dir * (length - 6))
		if geyser then
			if gUp <= 0.01 or gFade >= 1 then
				geyser:SetTransparency(1)
			else
				geyser:SetSize(Vector3.new(14 * (1 - 0.4 * gFade), 28 * gUp, 14 * (1 - 0.4 * gFade)))
				geyser:PivotTo(gAt)
				geyser:Spin(8)
				geyser:SetTransparency(math.clamp(0.05 + gFade, 0, 1))
			end
		end
		if geyserCore then
			if gUp <= 0.01 or gFade >= 1 then
				geyserCore:SetTransparency(1)
			else
				geyserCore:SetSize(Vector3.new(5, 26 * gUp, 5))
				geyserCore:PivotTo(gAt)
				geyserCore:SetTransparency(math.clamp(0.05 + gFade * 1.2, 0, 1))
			end
		end
		stamp(st, "geyser", 28 * gUp * (1 - gFade))
		if t >= travelEnd and not burstEnd then
			burstEnd = true
			cue("LodeBurst", st, origin + dir * length)
			local endPoint = origin + dir * (length - 4)
			sburst(st, "NuggetBurst", { at = cameraFacing(endPoint), size = if Species then 70 else 36, lifetime = 1.2 })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(endPoint + UP * 6), size = 22, lifetime = 0.5, color = TINT })
		end
		return t < fadeEnd + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.16, 0.4)
		-- spread and beat the wings, rear up, then slam the forelegs down into the vein
		spread(motion, 30, 30, load)
		buzz(motion, t, 30, load + strike, 16)
		pump(motion, t, load)
		pose(motion, "spine", rot(22, 0, 0), load)
		-- b06-1210 foot lock: the drop lands on the forelegs at the floor (was spine -12, forelegs -26, lift -0.4: the
		-- front feet sank 1.1-1.5 studs at release); offline castsim + Play sink trace keep every sole >= -0.1
		pose(motion, "spine", rot(-10, 0, 0), strike)
		pose(motion, "head", rot(-18, 0, 0), strike)
		pose(motion, "foreL", rot(30, 0, 0), load)
		pose(motion, "foreR", rot(30, 0, 0), load)
		pose(motion, "foreL", rot(24, 0, 0), strike)
		pose(motion, "foreR", rot(24, 0, 0), strike)
		lift(motion, 1.8, load)
		lift(motion, 0.35, strike)
		legsBrace(motion, strike)
	end
end

-- F · Coin toss (BARRAGE F-M): a spinning fountain of coins 13 tall springs up in front of it and flings a fan of thirty
-- gold coins 4 across; each rings as it hits.
function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local reach = fp.radius or 32
	local angle = fp.angle or 140
	local sweep = math.max(0.2, sweepOf(st))
	local reduced = st.quality == "Reduced"
	local base = origin + dir * 4
	local nFount = if reduced then 8 else 14
	local nFly = if reduced then 14 else 30
	local fountain = {}
	for i = 1, nFount do
		fountain[i] = coinPart(st, 0.85, i % 4 == 0)
	end
	local column = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(2.4, 13, 2.4) })
	local flyers = {}
	for i = 1, nFly do
		local a = rad(((i - 0.5) / nFly - 0.5) * angle * 0.94 + (hash(i * 1.7) - 0.5) * 4)
		local ray = dir * math.cos(a) + right * math.sin(a)
		local dist = reach * (0.55 + 0.4 * hash(i * 5.3))
		flyers[i] = { part = coinPart(st, 1, i % 5 == 0), ray = ray, dist = dist, spin = 8 + 10 * hash(i), seed = hash(i * 2.9),
			land = st.contactAt + sweep * (dist / reach), rung = false }
	end
	local released = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 6)
			cue("CoinToss", st, base)
			burst(st, "Energy", "SparkShower", { at = CFrame.new(base + UP * 10), size = 16, lifetime = 0.6, color = TINT })
		end
		-- fountain: coins spiral up the column over the wind-up, hold through release, then peel off the top
		local grow = easeOut(window(t, st.windupAt + 0.04, st.releaseAt), 1.8)
		local peel = window(t, st.releaseAt + 0.02, st.contactAt + 0.22)
		for i, p in fountain do
			if p then
				local k = (i - 0.5) / nFount
				local y = 0.6 + 12.4 * k * grow
				local gone = peel > (1 - k) -- the top coins leave first
				if grow <= 0.02 or gone then
					p.Transparency = 1
				else
					local a = t * 9 + k * 7
					local rr = 1.6 + 0.6 * math.sin(k * 9)
					p.CFrame = CFrame.new(base + UP * y + (dir * math.cos(a) + right * math.sin(a)) * rr) * CFrame.Angles(0, a, rad(70))
					p.Transparency = 0
				end
			end
		end
		if column then
			if grow <= 0.02 then
				column:SetTransparency(1)
			else
				column:SetSize(Vector3.new(2.2, 13 * grow * (1 - 0.8 * peel), 2.2))
				column:PivotTo(CFrame.new(base))
				column:Spin(10)
				column:SetTransparency(math.clamp(0.15 + peel * 0.9, 0, 1))
			end
		end
		stamp(st, "fountain", 13 * grow * (1 - peel))
		-- flight: each coin leaves the fountain top, spins along its ray and lands as the sweep front reaches it
		local landedN = 0
		for i, f in flyers do
			local p = f.part
			if not p then
				continue
			end
			local leave = st.releaseAt + 0.03 * (i % 6)
			if t < leave then
				p.Transparency = 1
				continue
			end
			local k = window(t, leave, f.land)
			local start = base + UP * (10 + 3 * f.seed)
			local stop = origin + f.ray * f.dist + UP * 0.35
			local pos = start:Lerp(stop, k) + UP * (math.sin(k * math.pi) * (3 + 3 * f.seed))
			local fade = window(t, f.land + 0.35 + 0.2 * f.seed, st.tailUntil)
			if k < 1 then
				p.CFrame = CFrame.lookAlong(pos, f.ray) * CFrame.Angles(t * f.spin, 0, rad(90))
			else
				landedN += 1
				p.CFrame = CFrame.new(stop) * CFrame.Angles(0, f.seed * 6, rad(90))
				if not f.rung then
					f.rung = true
					if not reduced or i % 2 == 0 then
						burst(st, "Energy", "RingPulse", { at = cameraFacing(stop + UP * 2), size = 6, lifetime = 0.35, brightness = 2, color = TINT })
					end
					if i % 4 == 0 then
						cue("CoinRing", st, stop)
					end
				end
			end
			p.Transparency = math.clamp(fade * 1.1, 0, 1)
		end
		stamp(st, "coins", (nFly - landedN) + landedN * 0.3)
		if not st.coinShower and t >= st.contactAt then
			st.coinShower = true
			sburst(st, "CoinShower", { at = cameraFacing(origin + dir * reach * 0.6 + UP * 4), size = 46, lifetime = 1.0 })
		end
		return t < st.tailUntil + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.1, 0.3)
		-- crouch and draw the wings back, then flick them forward like a thumb flicking a coin
		spread(motion, -16, 18, load)
		spread(motion, 34, 10, strike)
		buzz(motion, t, 18, load, 12)
		pump(motion, t, load + strike)
		-- b06-1210 foot lock: a nose-down draw over standing feet (was spine -10, lift -0.5: the front feet sank 1.1
		-- studs around release); offline castsim + Play sink trace keep every sole >= -0.1
		pose(motion, "spine", rot(-4, 0, 0), load)
		pose(motion, "spine", rot(12, 0, 0), strike)
		pose(motion, "head", rot(14, 0, 0), strike)
		lift(motion, 0.25, load)
		lift(motion, 0.9, strike)
	end
end

-- R · Statue garden (NOVA D-M): a ring of upright gold-leaf petals 17 tall opens outward from it and lays down as a gold
-- floor; every enemy in the disc becomes a gold statue (statues drawn by the gilding overlay from the hook events).
function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 22
	local sweep = math.max(0.25, sweepOf(st))
	local travelEnd = st.contactAt + sweep
	local reduced = st.quality == "Reduced"
	local n = if reduced then 10 else 16
	local petals = {}
	for i = 1, n do
		local a = (i - 0.5) / n * 2 * math.pi
		petals[i] = {
			a = a,
			outer = mesh(st, "FeatherBlade", { material = Enum.Material.Foil, color = if i % 2 == 0 then GOLD_DEEP else GOLD, outline = true, outlineColor = UMBER, size = Vector3.new(6, 17, 1.2) }),
			inner = if not reduced or i % 2 == 0 then mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = if i % 2 == 0 then CORE else PALE, outline = false, size = Vector3.new(3.4, 13, 0.9) }) else nil,
		}
	end
	local disc = mesh(st, "DiscRipple", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(4, 0.25, 4) })
	addLayer(st, plating(st, { kind = "disc", origin = origin, dir = dir, radius = radius * 0.97, t0 = st.contactAt, t1 = travelEnd, hold = 1.0, count = if reduced then 8 else 14 }))
	local released = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 8)
			cue("StatueGarden", st, origin)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + UP * 0.2), size = radius * 2, lifetime = 0.6, color = TINT })
		end
		-- the bud: petals stand closed round the caster through the wind-up, then open outward with the ripple
		local bud = easeOut(window(t, st.windupAt + 0.05, st.releaseAt), 2)
		local k = easeOut(window(t, st.contactAt - 0.02, travelEnd), 1.5)
		local fade = window(t, travelEnd + 0.4, st.tailUntil)
		local r = 4 + (radius - 4.5) * k
		local layDown = smooth(window(k, 0.45, 1)) -- upright until halfway, then lying out to 62 deg
		local camAway = towardCamera(origin)
		local tallest = 0
		for i, petal in petals do
			local ray = dir * math.cos(petal.a) + right * math.sin(petal.a)
			-- cull the near arc in the camera cone (no camera inside the ring, no opaque wall over the caster)
			local culled = ray:Dot(camAway) > math.cos(rad(42)) and r > 5
			local tilt = 62 * layDown
			local hgt = 17 * bud * (1 - 0.2 * fade)
			local base = CFrame.lookAlong(origin + ray * r, ray) * rot(-tilt, 0, 0)
			if petal.outer then
				if bud <= 0.02 or culled then
					petal.outer:SetTransparency(1)
				else
					petal.outer:SetSize(Vector3.new(6 * (0.7 + 0.3 * k), hgt, 1.2))
					petal.outer:PivotTo(base * rot(0, 180, 0))
					petal.outer:SetTransparency(math.clamp(fade * 1.1, 0, 1))
					tallest = math.max(tallest, hgt * math.cos(rad(tilt)))
				end
			end
			if petal.inner then
				if bud <= 0.02 or culled then
					petal.inner:SetTransparency(1)
				else
					petal.inner:SetSize(Vector3.new(3.4, hgt * 0.76, 0.9))
					petal.inner:PivotTo(base * rot(0, 180, 0) * CFrame.new(0, 0, -0.45))
					petal.inner:SetTransparency(math.clamp(0.1 + fade * 1.2, 0, 1))
				end
			end
		end
		if disc then
			if t < st.contactAt - 0.02 then
				disc:SetTransparency(1)
			else
				disc:SetSize(Vector3.new(2 * r, 0.25, 2 * r))
				disc:PivotTo(CFrame.new(origin + UP * 0.15))
				disc:SetTransparency(math.clamp(0.25 + 0.75 * window(t, travelEnd, travelEnd + 0.6), 0, 1))
			end
		end
		stamp(st, "petals", tallest * (1 - fade))
		if not st.rimLeaf and t >= st.contactAt + 0.1 then
			st.rimLeaf = true
			for j = 0, if reduced then 1 else 3 do
				local a = (j / 4) * 2 * math.pi + 0.4
				local ray = dir * math.cos(a) + right * math.sin(a)
				if ray:Dot(camAway) < 0.5 then
					sburst(st, "GildShimmer", { at = cameraFacing(origin + ray * radius * 0.75), size = 30, lifetime = 0.85 })
				end
			end
		end
		return t < st.tailUntil + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.45)
		-- rise on the legs with the wings folded tight, then throw them wide open (the petals open with them)
		spread(motion, -10, -14, load)
		spread(motion, 40, 34, strike)
		buzz(motion, t, 14, load, 18)
		pump(motion, t, load)
		pose(motion, "spine", rot(18, 0, 0), load)
		pose(motion, "head", rot(-14, 0, 0), strike)
		lift(motion, 1.4, load + strike * 0.5)
		legsBrace(motion, strike)
	end
end

-- ── Q set piece: the amber sky, one per client ─────────────────────────────────────────────────────────────────
local amberSky = nil

local function attachAmberLighting(sk)
	if sk.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "L18AmberGrade"
	grade.Enabled = true
	grade.Parent = game:GetService("Lighting")
	sk.grade = grade
	-- The sky goes amber: the scene's Atmosphere is tinted honey-orange for the set piece and restored at its end
	-- (one per client; a second Q extends it).
	local atmo = game:GetService("Lighting"):FindFirstChildOfClass("Atmosphere")
	if atmo then
		sk.atmo = { inst = atmo, Color = atmo.Color, Decay = atmo.Decay, Haze = atmo.Haze, Glare = atmo.Glare, Density = atmo.Density }
	end
end

local function acquireSky(st, center)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if amberSky and not amberSky.done then
		if st.tailUntil > amberSky.untilAt then
			amberSky.untilAt = st.tailUntil
			amberSky.refresh = true
		end
		if ownerManual then
			attachAmberLighting(amberSky)
		end
		return amberSky
	end
	local reduced = st.quality == "Reduced"
	local sk = { center = center, startAt = st.windupAt + 0.1, fullAt = st.contactAt, untilAt = st.tailUntil, reduced = reduced,
		poolId = tostring(st.castId) .. "#sky", bakes = {}, clumps = {} }
	sk.ghost = { castId = sk.poolId, quality = st.quality, meshes = {}, flips = {} }
	local count = if reduced then 3 else 6
	for i = 1, count do
		sk.clumps[i] = { angle = (i - 1) / count * 2 * math.pi + 0.4, h = 26 + 14 * hash(i * 3.1), r = 44 + 16 * hash(i * 1.3) }
	end
	if ownerManual then
		attachAmberLighting(sk)
	end
	amberSky = sk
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
	local a = sk.atmo
	if a and a.inst.Parent then
		a.inst.Color, a.inst.Decay, a.inst.Haze, a.inst.Glare, a.inst.Density = a.Color, a.Decay, a.Haze, a.Glare, a.Density
	end
	if amberSky == sk then
		amberSky = nil
	end
end

local function stepSky(now)
	local sk = amberSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.9, sk.untilAt))
	if sk.refresh then
		sk.refresh = false
		for _, h in sk.bakes do
			stopFlip(h)
		end
		table.clear(sk.bakes)
	end
	-- The amber air bakes only from the species AmberMotes sheet; with no clean sheet the layer is left out (lead: no
	-- stand-in ships) and the sky is the Atmosphere and grade alone.
	if #sk.bakes == 0 and now >= sk.startAt and not (Species and Species.AmberMotes) then
		sk.bakes[1] = false
	end
	if #sk.bakes == 0 and now >= sk.startAt then
		for _, clump in sk.clumps do
			local pos = sk.center + Vector3.new(math.cos(clump.angle) * clump.r, clump.h, math.sin(clump.angle) * clump.r)
			local h = nil
			if Flip then
				local ok, handle = pcall(Flip.Burst, LIB, "AmberMotes", {
					at = function()
						return cameraFacing(pos)
					end,
					size = 60,
					loopFor = math.max(0.2, sk.untilAt - now),
					lifetime = math.max(0.2, sk.untilAt - now),
					brightness = 1.4,
					color = TINT_AMBER,
					passes = if sk.reduced or (Species and Species.AmberMotes) then { "dark", "emissive" } else { "dark", "emissive", "core" }, -- AmberMotes bakes no core
					castId = sk.poolId,
					quality = if sk.reduced then "Reduced" else "Full",
					speciesId = KIT_ID,
				})
				h = ok and handle or nil
			end
			if h then
				table.insert(sk.bakes, h)
			end
		end
		if #sk.bakes == 0 then
			sk.bakes[1] = false
		end
	end
	-- The amber grade: honey-orange tint, warmer and a touch darker with more contrast (the umber dark value).
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 90) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	if sk.grade then
		sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 234, 204), amount) -- light: whites stay white-hot (the Atmosphere carries the amber sky)
		sk.grade.Saturation = 0.12 * amount
		sk.grade.Contrast = 0.18 * amount
		sk.grade.Brightness = -0.03 * amount
	end
	local a = sk.atmo
	if a and a.inst.Parent then
		a.inst.Color = a.Color:Lerp(Color3.fromRGB(255, 150, 50), amount)
		a.inst.Decay = a.Decay:Lerp(Color3.fromRGB(110, 52, 16), amount)
		a.inst.Haze = a.Haze + (2.6 - a.Haze) * amount
		a.inst.Glare = a.Glare + (1.2 - a.Glare) * amount
		a.inst.Density = a.Density + (math.max(a.Density, 0.38) - a.Density) * amount
	end
end

-- Q · Treasury (PILLAR, MULTI 2 x D-L at the target).
-- Phase 1 (part 1, a 0.5 s sweep): the floor of the footprint turns to a sheet of gold under an amber sky and every enemy
-- in it becomes a statue. A vault door 40 across hangs beyond the mountain's spot, off to the caster's left and leaned
-- back toward the follow camera; it swings open at release and a torrent of coins, crowns and gold bars pours from it for
-- 2 s, piling into a mountain 35 tall over the statues. Phase 2 (part 2): the mountain bursts into a shower of coins.
function Moves.Q(st)
	local _, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local p1 = fp.parts and fp.parts[1]
	local center = (p1 and typeof(p1.origin) == "Vector3" and p1.origin) or ((st.origin or Vector3.zero) + dir * 40)
	local radius = (p1 and p1.radius) or 30
	local reduced = st.quality == "Reduced"
	st.floorY = center.Y
	local tPour0 = st.releaseAt + 0.05 -- the pour starts as the door opens, so the mountain shows in the held frame beside it
	local tPour1 = st.contactAt + 2.0
	local tBurst = partAt(st, 2)
	local heapH, heapR = 35, 18

	acquireSky(st, center)

	-- ── The gold sheet (part 1 sweep): a Foil disc spreading over the footprint with a pale ring at its edge.
	local sheet = own(st, "Cylinder", GOLD, Enum.Material.Foil, Vector3.new(0.2, 2, 2))
	local sheetRing = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = PALE, outline = false, size = Vector3.new(4, 0.4, 4) })
	local sheetEnd = partAt(st, 1) + math.max(0.3, sweepOf(st))

	-- ── The vault door: umber iron frame, gold face with bolts and a wheel, a white-gold glowing mouth behind it.
	-- Framing (default follow camera, frame top about 13 + 0.257 D studs at distance D): the mountain fills the frame's
	-- height at the target, so the door hangs beside and beyond it (caster's left), low enough to read whole.
	local vaultCenter = center + dir * 22 - right * 36 + UP * 22
	local facing = unitFlat((center + UP * 20) - vaultCenter, -dir) -- the door faces the mountain and the camera
	local doorFrame = CFrame.lookAlong(vaultCenter, facing) * rot(30, 0, 0) -- leaned back 30 deg (face up toward the camera)
	local vault = {
		frame = own(st, "Cylinder", UMBER_LIFT, Enum.Material.Metal, Vector3.new(3, 46, 46), "RimDisc", not reduced),
		mouth = own(st, "Cylinder", CORE, Enum.Material.Neon, Vector3.new(0.6, 36, 36), "RimDisc"),
		door = own(st, "Cylinder", GOLD, Enum.Material.SmoothPlastic, Vector3.new(2.2, 40, 40), "RimDisc", not reduced),
		ring = own(st, "Cylinder", UMBER_LIFT, Enum.Material.SmoothPlastic, Vector3.new(2.5, 31, 31), "RimDisc"),
		face = own(st, "Cylinder", PALE, Enum.Material.SmoothPlastic, Vector3.new(2.7, 28, 28), "RimDisc"),
		hub = own(st, "Cylinder", PALE, Enum.Material.Neon, Vector3.new(2.8, 6, 6), "RimDisc"),
		spokes = {},
		bolts = {},
	}
	for i = 1, 3 do
		vault.spokes[i] = own(st, "Block", UMBER, Enum.Material.SmoothPlastic, Vector3.new(1.6, 22, 1.6), "BeamCylinder")
	end
	for i = 1, if reduced then 6 else 10 do
		vault.bolts[i] = own(st, "Cylinder", CORE, Enum.Material.Neon, Vector3.new(1.2, 2.6, 2.6), "RimDisc")
	end

	-- ── The pour: a torrent of coins, crowns and bars along an arc from the vault's mouth onto the mountain.
	local stream = {}
	local nStream = if reduced then 14 else 30
	for i = 1, nStream do
		local kind = i % 7
		local p
		if kind == 3 then
			p = own(st, "Block", GOLD_DEEP, Enum.Material.Metal, Vector3.new(4, 1.6, 2), "gold") -- a gold bar
		elseif kind == 5 then
			p = own(st, "Cylinder", PALE, Enum.Material.Neon, Vector3.new(1.4, 3.6, 3.6), "RimDisc") -- a crown's ring
		else
			p = coinPart(st, 1.1, kind == 1)
		end
		stream[i] = { part = p, phase = (i - 1) / nStream, wob = hash(i * 4.7) }
	end
	local torrent = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(6, 10, 6) })

	-- ── The mountain: stacked gold tiers (coin strata) narrowing to a point, each with an umber step under it, and a
	-- pale cap; it grows with the pour and bursts at part 2.
	local tiers = {}
	local nTiers = if reduced then 6 else 9
	for i = 1, nTiers do
		local k = (i - 1) / nTiers
		tiers[i] = {
			k = k,
			body = own(st, "Cylinder", if i % 2 == 0 then GOLD else PALE, if i % 3 == 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1), "RimDisc"),
			off = Vector3.new(hash(i * 3.3) - 0.5, 0, hash(i * 7.7) - 0.5) * 2.2,
			step = if not reduced or i % 2 == 1 then own(st, "Cylinder", UMBER, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1), "RimDisc") else nil,
		}
	end
	local cap = mesh(st, "SpikeCluster", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(7, 8, 6) })
	local studs = {}
	for i = 1, if reduced then 5 else 10 do
		studs[i] = { part = if i % 3 == 0 then own(st, "Block", GOLD_DEEP, Enum.Material.Metal, Vector3.new(3, 1.2, 1.5), "gold") else coinPart(st, 0.9, i % 4 == 1), a = hash(i * 2.3) * 2 * math.pi, k = 0.1 + 0.75 * hash(i * 6.1) }
	end
	-- burst coins thrown out at part 2
	local flung = {}
	for i = 1, if reduced then 6 else 16 do
		flung[i] = { part = coinPart(st, 1.2, i % 3 == 0), dir = (Vector3.new(hash(i * 1.1) - 0.5, 1.2 + 1.2 * hash(i * 9.2), hash(i * 3.7) - 0.5)).Unit, speed = 34 + 26 * hash(i * 5.5), spin = 6 + 8 * hash(i) }
	end
	-- Phase 2 hero: the mountain bursts upward as a column of coins 50 tall (PILLAR), white-hot core inside a gold body.
	local pillar = mesh(st, "PillarColumn", { material = Enum.Material.Neon, color = GOLD, outline = false, size = Vector3.new(14, 50, 14) })
	local pillarCore = mesh(st, "BeamCylinder", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(5, 50, 5) })

	local function heapHeight(t)
		local grow = easeOut(window(t, tPour0 + 0.1, tPour1), 2.6) -- rises fast at first, so it shows beside the open door
		return heapH * grow
	end

	local opened, burstDone, released = false, false, false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 9)
			cue("TreasuryCall", st, center)
		end
		-- ── sheet
		local sk = window(t, partAt(st, 1) - 0.02, sheetEnd)
		local sheetFade = window(t, tBurst + 0.6, st.tailUntil)
		local sr = radius * 0.98 * easeOut(sk, 1.6)
		if sheet then
			if sk <= 0 then
				sheet.Transparency = 1
			else
				sheet.Size = Vector3.new(0.2, 2 * sr, 2 * sr)
				sheet.CFrame = CFrame.new(center + UP * 0.12) * CFrame.Angles(0, 0, rad(90))
				sheet.Transparency = math.clamp(0.05 + sheetFade, 0, 1)
			end
		end
		if sheetRing then
			if sk <= 0 or sk >= 1 and t > sheetEnd + 0.4 then
				sheetRing:SetTransparency(1)
			else
				sheetRing:SetSize(Vector3.new(2 * sr, 0.4, 2 * sr))
				sheetRing:PivotTo(CFrame.new(center + UP * 0.2))
				sheetRing:SetTransparency(math.clamp(0.1 + 0.9 * window(t, sheetEnd, sheetEnd + 0.4), 0, 1))
			end
		end
		stamp(st, "sheet", sr * (1 - sheetFade))
		-- ── vault: fades in during the wind-up (descending a little), swings open at release, closes after the pour
		local appear = easeOut(window(t, st.windupAt + 0.15, st.releaseAt - 0.1), 2)
		local open = smooth(window(t, st.releaseAt - 0.15, st.contactAt + 0.35))
		local shut = smooth(window(t, tPour1 + 0.2, tBurst + 0.7))
		local vanish = window(t, tBurst + 0.9, st.tailUntil)
		local swing = 105 * open * (1 - 0.85 * shut) -- toward the viewer (+ about the hinge's Y)
		local vf = doorFrame + UP * (6 * (1 - appear))
		local alpha = if appear <= 0.02 then 1 else math.clamp(1 - appear + vanish, 0, 1)
		-- The door hinges on its left edge (from the camera's view), swinging toward the viewer.
		local hinge = vf * CFrame.new(-20, 0, 0)
		local doorCf = hinge * rot(0, swing, 0) * CFrame.new(20, 0, -1.5)
		local cyl = CFrame.Angles(0, rad(90), 0) -- a Cylinder's axis is local X: turn it to face along -Z
		if vault.frame then
			vault.frame.CFrame = vf * CFrame.new(0, 0, 1.6) * cyl
			vault.frame.Transparency = alpha
		end
		if vault.mouth then
			vault.mouth.CFrame = vf * CFrame.new(0, 0, -0.2) * cyl
			vault.mouth.Transparency = if open > 0.05 then math.clamp(alpha + 0.05, 0, 1) else 1
			vault.mouth.Color = AMBER:Lerp(Color3.new(1, 1, 1), 0.4 + 0.6 * open * (1 - shut))
		end
		if vault.door then
			vault.door.CFrame = doorCf * cyl
			vault.door.Transparency = alpha
		end
		if vault.ring then
			vault.ring.CFrame = doorCf * CFrame.new(0, 0, -1.4) * cyl
			vault.ring.Transparency = alpha
		end
		if vault.face then
			vault.face.CFrame = doorCf * CFrame.new(0, 0, -1.6) * cyl
			vault.face.Transparency = alpha
		end
		if vault.hub then
			vault.hub.CFrame = doorCf * CFrame.new(0, 0, -2.4) * cyl
			vault.hub.Transparency = alpha
		end
		for i, s in vault.spokes do
			if s then
				s.CFrame = doorCf * CFrame.new(0, 0, -2.6) * rot(0, 0, (i - 1) * 60 + 25 * open)
				s.Transparency = alpha
			end
		end
		for i, b in vault.bolts do
			if b then
				local a = (i - 1) / #vault.bolts * 2 * math.pi
				b.CFrame = doorCf * CFrame.new(math.cos(a) * 17.5, math.sin(a) * 17.5, -1.6) * cyl
				b.Transparency = alpha
			end
		end
		if open > 0.2 and not opened then
			opened = true
			cue("VaultOpen", st, vaultCenter)
			burst(st, "Energy", "Starburst", { at = cameraFacing(vf.Position + facing * 3), size = 40, lifetime = 0.6, color = TINT_AMBER })
			sburst(st, "CoinShower", { at = cameraFacing(vf.Position + facing * 4), size = 60, lifetime = 1.2 })
		end
		stamp(st, "vault", (1 - alpha) * 40)
		-- ── pour: the torrent arcs from the mouth onto the mountain's upper flank, coins streaming along it
		local mouth = vf.Position + facing * 3
		local hNow = heapHeight(t)
		local landing = center - right * 6 + UP * math.max(4, hNow * 0.55)
		local mid = mouth:Lerp(landing, 0.5) + UP * 9
		local pouring = t >= tPour0 - 0.1 and t <= tPour1 + 0.15
		local pourAmt = envelope(t, tPour0 - 0.1, tPour1 + 0.15, 0.15, 0.2)
		local function arc(k)
			local a = mouth:Lerp(mid, k)
			local b = mid:Lerp(landing, k)
			return a:Lerp(b, k)
		end
		for _, s in stream do
			local p = s.part
			if p then
				if not pouring then
					p.Transparency = 1
				else
					local k = (s.phase + (t - tPour0) * 1.4) % 1
					local pos = arc(k) + right * ((s.wob - 0.5) * 4) + UP * ((s.wob - 0.5) * 2)
					local ahead = arc(math.min(1, k + 0.05)) - arc(k)
					p.CFrame = CFrame.lookAlong(pos, if ahead.Magnitude > 1e-3 then ahead.Unit else -UP) * CFrame.Angles(t * (6 + 6 * s.wob), 0, 0)
					p.Transparency = math.clamp(1 - pourAmt, 0, 1)
				end
			end
		end
		if torrent then
			if pourAmt <= 0.02 then
				torrent:SetTransparency(1)
			else
				-- a glowing core inside the stream: two segments of the arc
				local a, b = arc(0.15), arc(0.85)
				local len = (b - a).Magnitude
				torrent:SetSize(Vector3.new(3.2, len, 3.2))
				torrent:PivotTo(CFrame.lookAt(a, b) * CFrame.Angles(rad(-90), 0, 0))
				torrent:SetTransparency(math.clamp(0.35 + (1 - pourAmt), 0, 1))
			end
		end
		if pouring and not st.pourBakes then
			st.pourBakes = true
			local spots = if reduced then { 0.5 } else { 0.2, 0.55, 0.9 }
			for _, k in spots do
				burst(st, "Energy", "SparkShower", { at = function()
					return cameraFacing(arc(k))
				end, size = 18, loopFor = math.max(0.3, tPour1 - t), color = TINT })
			end
		end
		stamp(st, "pour", pourAmt * 40)
		-- ── mountain: tiers stack up with the pour; at part 2 they burst outward and fall
		local blown = window(t, tBurst, tBurst + 0.35)
		local blowFade = window(t, tBurst + 0.2, tBurst + 0.9)
		for i, tier in tiers do
			local yBase = heapH * tier.k
			local tierH = heapH / nTiers + 0.4
			local grownTo = hNow - yBase
			local show = math.clamp(grownTo / tierH, 0, 1)
			local r = heapR * (1 - tier.k * 0.92) * (0.75 + 0.25 * show)
			local outward = blown * (10 + 18 * tier.k)
			local up = blown * (6 + 10 * tier.k) - blowFade * 4
			local cf = CFrame.new(center + tier.off * (1 - tier.k) + UP * (yBase + tierH * 0.5 * show + up)) * CFrame.Angles(0, i * 0.7, rad(90))
			if tier.body then
				if show <= 0.02 or blowFade >= 1 then
					tier.body.Transparency = 1
				else
					tier.body.Size = Vector3.new(math.max(0.3, tierH * show), 2 * (r + outward * 0.4), 2 * (r + outward * 0.4))
					tier.body.CFrame = cf
					tier.body.Transparency = math.clamp(blown * 0.4 + blowFade, 0, 1)
				end
			end
			if tier.step then
				if show <= 0.02 or blowFade >= 1 then
					tier.step.Transparency = 1
				else
					tier.step.Size = Vector3.new(0.6, 2 * (r + 0.7), 2 * (r + 0.7))
					tier.step.CFrame = CFrame.new(center + UP * (yBase + 0.25 + up)) * CFrame.Angles(0, 0, rad(90))
					tier.step.Transparency = math.clamp(0.15 + blown + blowFade, 0, 1)
				end
			end
		end
		for _, s in studs do
			local p = s.part
			if p then
				local y = heapH * s.k
				if hNow < y + 1 or blowFade >= 1 then
					p.Transparency = 1
				else
					local r = heapR * (1 - s.k * 0.92) + 0.5
					local ray = dir * math.cos(s.a) + right * math.sin(s.a)
					p.CFrame = CFrame.lookAlong(center + ray * (r + blown * 14) + UP * (y + 0.8 + blown * 8), ray) * rot(-35, 0, 0)
					p.Transparency = math.clamp(blowFade, 0, 1)
				end
			end
		end
		if cap then
			if hNow < heapH * 0.6 or blown >= 1 then
				cap:SetTransparency(1)
			else
				cap:SetSize(Vector3.new(7, 8, 6))
				cap:PivotTo(CFrame.new(center + UP * (hNow - 2)))
				cap:SetTransparency(math.clamp(blown * 1.5, 0, 1))
			end
		end
		stamp(st, "mountain", hNow * (1 - blown))
		-- the coin pillar: erupts from the mountain at part 2 to 50 tall, holds, then thins into the shower
		local pUp = easeOut(window(t, tBurst - 0.03, tBurst + 0.22), 2.2)
		local pFade = window(t, tBurst + 0.55, tBurst + 1.15)
		local pH = 50 * pUp
		if pillar then
			if pUp <= 0.01 or pFade >= 1 then
				pillar:SetTransparency(1)
			else
				pillar:SetSize(Vector3.new(14 * (1 - 0.4 * pFade), pH, 14 * (1 - 0.4 * pFade)))
				pillar:PivotTo(CFrame.new(center))
				pillar:Spin(7)
				pillar:SetTransparency(math.clamp(0.05 + pFade, 0, 1))
			end
		end
		if pillarCore then
			if pUp <= 0.01 or pFade >= 1 then
				pillarCore:SetTransparency(1)
			else
				pillarCore:SetSize(Vector3.new(5 * (1 - 0.6 * pFade), pH * 0.92, 5 * (1 - 0.6 * pFade)))
				pillarCore:PivotTo(CFrame.new(center))
				pillarCore:SetTransparency(math.clamp(0.05 + pFade * 1.2, 0, 1))
			end
		end
		stamp(st, "pillar", pH * (1 - pFade))
		if not st.heapDust and t >= tPour0 + 0.3 then
			st.heapDust = true
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center), size = heapR * 2.4, lifetime = 1.4, color = { dark = UMBER, emissive = AMBER, core = CORE } })
		end
		if t >= tBurst - 0.01 and not burstDone then
			burstDone = true
			cue("MountainBurst", st, center)
			sburst(st, "CoinShower", { at = cameraFacing(center + UP * heapH * 0.45), size = 100, lifetime = 1.6 })
			burst(st, "Energy", "EnergyImpact", { at = CFrame.new(center + UP * heapH * 0.5), size = 34, lifetime = 0.5, color = TINT })
			if not reduced then
				sburst(st, "NuggetBurst", { at = cameraFacing(center), size = 90, lifetime = 1.2 })
			end
		end
		for _, f in flung do
			local p = f.part
			if p then
				if t < tBurst then
					p.Transparency = 1
				else
					local dt = t - tBurst
					local pos = center + UP * heapH * 0.5 + f.dir * f.speed * dt - UP * 30 * dt * dt
					if pos.Y < center.Y + 0.4 then
						pos = Vector3.new(pos.X, center.Y + 0.4, pos.Z)
					end
					p.CFrame = CFrame.new(pos) * CFrame.Angles(dt * f.spin, dt * f.spin * 0.7, 0)
					p.Transparency = math.clamp(window(t, tBurst + 1.0, st.tailUntil) * 1.1, 0, 1)
				end
			end
		end
		return t < st.tailUntil + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.3, 0.8)
		-- the cicada climbs on its legs, raises both wings high and buzzes the vault open (a long rising note), then
		-- holds them spread over the pour and beats once at the burst
		local hold = envelope(t, st.releaseAt, tBurst + 0.2, 0.2, 0.3)
		spread(motion, 22, 44, load + hold * 0.8)
		buzz(motion, t, 26 + 14 * load, load + hold, 20)
		pump(motion, t, load + hold)
		pose(motion, "spine", rot(26, 0, 0), load)
		pose(motion, "spine", rot(14, 0, 0), hold)
		pose(motion, "head", rot(-16, 0, 0), strike + hold * 0.6)
		lift(motion, 2.2, load + hold * 0.7)
		legsBrace(motion, load)
		local beat = envelope(t, tBurst - 0.08, tBurst + 0.3, 0.06, 0.24)
		spread(motion, 40, -10, beat)
	end
end

-- ── Gilding overlay: gold creeping up gilded enemies, gold statues, coin bursts on breaks ─────────────────────
local ENEMY_TAG = "BatEnemy"
local enemyById = {}
local gilded = {} -- enemyId -> { model, stage, stageUntil, statueUntil, parts = { boots, shell, plinth, rim }, born }

local function enemyModel(id)
	if id == nil then
		return nil
	end
	local m = enemyById[id]
	if m and m.Parent and m:GetAttribute("EnemyId") == id then
		return m
	end
	for _, model in CollectionService:GetTagged(ENEMY_TAG) do
		local eid = model:GetAttribute("EnemyId")
		if eid ~= nil then
			enemyById[eid] = model
		end
	end
	m = enemyById[id]
	return if m and m.Parent then m else nil
end

local function gildParts(g)
	if g.parts then
		return g.parts
	end
	local function part(shape, color, material)
		local p = newOwn(shape)
		p.Color, p.Material, p.Reflectance, p.Transparency = color, material, 0, 1
		return p
	end
	g.parts = {
		boots = part("Gold", GOLD, Enum.Material.Foil),
		shell = part("Gold", GOLD, Enum.Material.Metal),
		rim = part("Block", PALE, Enum.Material.Neon),
		plinth = part("Cylinder", UMBER, Enum.Material.SmoothPlastic),
	}
	return g.parts
end

local function dropGild(id)
	local g = gilded[id]
	if not g then
		return
	end
	gilded[id] = nil
	for _, p in g.parts or {} do
		law11Own[p] = nil
		releaseOwn(p)
	end
end

local function breakStatue(id, quality)
	local g = gilded[id]
	local model = (g and g.model) or enemyModel(id)
	local at = nil
	if model and model.Parent then
		local ok, cf, size = pcall(model.GetBoundingBox, model)
		if ok then
			at = cf.Position + UP * size.Y * 0.1
		end
	end
	stats.breaks += 1
	if at then
		-- "breaking a gold statue drops bonus coins": a visual coin burst only (owner decision pending; no currency)
		local ctx = { castId = "L18#break", quality = quality or "Full", meshes = {}, own = {}, ownCount = 0, flips = {} }
		sburst(ctx, "CoinShower", { at = cameraFacing(at), size = 26, lifetime = 1.0 })
		burst(ctx, "Energy", "MuzzleFlare", { at = cameraFacing(at), size = 6, lifetime = 0.25, color = TINT })
		cue("StatueBreak", nil, at)
	end
	if g then
		g.brokenAt = serverNow()
		g.stage = 0
		g.statueUntil = 0
	end
end

local function onGildTarget(target, now)
	local id = target.stageOf
	if id == nil then
		return
	end
	local g = gilded[id]
	if target.stripped then
		dropGild(id)
		return
	end
	local stage = tonumber(target.stage) or 0
	if stage <= 0 then
		dropGild(id)
		return
	end
	if not g then
		g = { born = now }
		gilded[id] = g
	end
	g.model = g.model or enemyModel(id)
	local wasStatue = (g.statueUntil or 0) > now
	g.stage = stage
	g.stageUntil = now + 4
	if target.statue then
		g.statueUntil = now + 2.5
		g.statueAt = now
		if not wasStatue then
			stats.statues += 1
		end
	elseif wasStatue then
		g.statueUntil = 0 -- broken (or re-gilded after a break): the shell goes
	end
	stats.gilds += 1
end

local function stepGilded(now)
	for id, g in gilded do
		local model = g.model
		if not model or not model.Parent or (g.stageUntil or 0) < now then
			dropGild(id)
			continue
		end
		local ok, cf, size = pcall(model.GetBoundingBox, model)
		if not ok then
			dropGild(id)
			continue
		end
		local parts = gildParts(g)
		local floorY = cf.Position.Y - size.Y * 0.5
		local statue = (g.statueUntil or 0) > now
		local born = clamp01((now - (g.statueAt or g.born or now)) / 0.15)
		local body = CFrame.new(cf.Position) * (cf - cf.Position)
		-- stage 1: gold creeping up the lower body
		local bootsH = size.Y * (if statue then 0 else 0.42)
		parts.boots.Size = Vector3.new(size.X * 0.9, math.max(0.2, bootsH), size.Z * 0.9) -- inside the body's silhouette (law 10)
		parts.boots.CFrame = body * CFrame.new(0, -size.Y * 0.5 + bootsH * 0.5, 0)
		parts.boots.Transparency = if statue or bootsH < 0.3 then 1 else 0.12
		-- statue: an opaque gold casing on an umber plinth with a white-gold rim at the top
		local shellH = size.Y * 1.04 * born
		parts.shell.Size = Vector3.new(size.X * 1.08, math.max(0.2, shellH), size.Z * 1.08)
		parts.shell.CFrame = body * CFrame.new(0, -size.Y * 0.5 + shellH * 0.5, 0)
		parts.shell.Transparency = if statue then 0 else 1
		parts.rim.Size = Vector3.new(size.X * 1.1, 0.35, size.Z * 1.1)
		parts.rim.CFrame = body * CFrame.new(0, -size.Y * 0.5 + shellH, 0)
		parts.rim.Transparency = if statue then 0.05 else 1
		local pr = math.max(size.X, size.Z) * 0.55
		parts.plinth.Size = Vector3.new(0.8, 2 * pr, 2 * pr)
		parts.plinth.CFrame = CFrame.new(Vector3.new(cf.Position.X, floorY + 0.4, cf.Position.Z)) * CFrame.Angles(0, 0, rad(90))
		parts.plinth.Transparency = if statue then 0.1 else 1
		for _, p in parts do
			law11Part(p, floorY)
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L18.Recent = recent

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
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L18] " .. tostring(err))
		end
	end
end

-- Hit results: a weakPoint hit is a statue breaking (markBonus consumed its Mark). CastPulse carries a damaging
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
		if r.weakPoint then
			breakStatue(r.enemyId, st.quality)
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
		if payload.verb == "Mark" and st then
			local now = serverNow()
			for _, target in payload.targets or {} do
				if type(target) == "table" and target.phase == "stage" and target.key == "Gild" then
					onGildTarget(target, now)
				end
			end
		end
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
		for id in gilded do
			dropGild(id)
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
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
					stats.errors += 1
					stats.lastError = tostring(err)
				end
			end
		end
	end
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
		L18.Stats.poseMicros += us
		L18.Stats.poseFrames += 1
		L18.Stats.poseMaxMicros = math.max(L18.Stats.poseMaxMicros, us)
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
	if not L18.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
		ok, err = pcall(stepGilded, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L18.Start()
	if started then
		return
	end
	started = true
	L18.connections = {}
	RunService:BindToRenderStep("L18SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L18.stopped then
			return
		end
		L18.connections[#L18.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "MuzzleFlare" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "EnergyImpact" },
			{ "Energy", "RingPulse" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" },
			{ "Impact", "FissureLine" } }
		if Species then
			for _, effect in { "GildShimmer", "NuggetBurst", "CoinShower", "AmberMotes" } do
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

function L18.Debug()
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
	local nGild = 0
	for _ in gilded do
		nGild += 1
	end
	return { stats = stats, pose = L18.Stats, live = live, gilded = nGild, sky = amberSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L18 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L18.WaitFreeze(slot, field, offset, kind, timeout)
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
		L18.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L18.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L18.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L18.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L18.Thaw()
	L18.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, statues) and require a fresh clone.
function L18.Stop()
	L18.stopped = true
	RunService:UnbindFromRenderStep("L18SpeciesLayers")
	for _, c in L18.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for id in gilded do
		dropGild(id)
	end
	if amberSky then
		endSky(amberSky)
	end
end

function L18.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L18.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L18StudioBridge")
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

function L18.LayerLog(castId)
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
function L18.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "CoinShower", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L18 atlas bodies with a full cast pose (the re-pose is per L18 body only).
function L18.Bench(n, frames)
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
			spread(motion, 30, 30, 1)
			buzz(motion, f / 60, 30, 1, 15)
			pump(motion, f / 60, 1)
			pose(motion, "spine", rot(18, 0, 0), 1)
			pose(motion, "head", rot(-14, 0, 0), 1)
			legsBrace(motion, 1)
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

L18.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L18StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L18StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L18[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L18.Start()

return L18
