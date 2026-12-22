--!nonstrict
-- S48 Cometrail species layers for the pet ability overhaul (Phase 4 batch 2, claude-ability-s48-1130).
--
-- Kit: Shared.Pets.AbilityKits.S48 (roster-1 "S48 Cometrail": human rocket, Tier 4, Rapid, comet white and deep-space
-- blue). Templates: S50 Sevenbell and S35 Luckdial (atlas bodies), S13 Haildrum (the law 11 per-part pass). This module
-- draws what is specific to the species on top of the Cast Director's shared spectacle stack: the comet tail of ice
-- (whip crescents, the skyward spiral, the long ribbon, the ice fans, the lingering tail fields), the comets (heads,
-- tails and dark haze built from parts per cast), the Q night sky set piece (one per client), the hero meshes
-- (VfxMeshPool), the Niagara layers (AbilityFlipbookPlayer: shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.S48CometrailNiagara, library "Cometrail") and the cast performance of the AtlasPetRig stoat. The avatar's
-- body belongs to the universal cast clip (AvatarCastAnimator); S48 only rides a comet head on its casting hand.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "S48". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- The hook's tail fields arrive as CastVerb "Slow" with `field` (server op "field"); each tail is drawn from that event
-- and lives exactly until field.expiresAt on the server clock, outliving its cast.
-- Ownership in motion: hand and body layers follow the caster socket every frame (the right hand for the avatar,
-- CastOrigin / the tail tip for the pet); comets, fans, ribbons and the impact are planted at their server positions.
-- Law 11: after every frame's layers, each pooled mesh and own part of a cast or tail whose centre lies inside a live
-- enemy warning and whose bottom is below floor + 4 keeps at most GroundReaction's warning opacity (S13's pass; the
-- column is tested at no lower than the floor, B7).
-- Performance: keyed by anatomical channel through CHANNELS (channel -> atlas group), so a rebuilt rig is a map edit.
--
-- Studio test entry: S48.Debug(), S48.LayerLog(), S48.WaitFreeze(), S48.FreezeAt(), S48.Bench() through S48StudioBridge.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local S48 = {}

local KIT_ID = "S48"
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local TAU = math.pi * 2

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
local MeshKit = optional(Vfx, "MeshKit")
local Soft = optional(controllers, "AbilitySoftVolume")
local Species = nil -- the species bakes (S48CometrailNiagara), registered as AbilityLibrary.Cometrail
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("S48CometrailNiagara")
	if libModule and mine then
		local ok, lib = pcall(require, libModule)
		local ok2, entries = pcall(require, mine)
		if ok and ok2 and type(lib) == "table" and type(entries) == "table" and next(entries) ~= nil then
			lib.Cometrail = lib.Cometrail or entries
			Species = entries
		end
	end
end

-- ── Palette (kit) ────────────────────────────────────────────────────────────────────────────────
local CORE = Color3.fromRGB(250, 251, 255) -- comet white
local BLUE = Color3.fromRGB(58, 92, 236) -- deep-space cobalt (saturated); no green, so never cyan
local BLUE_HOT = Color3.fromRGB(128, 156, 255)
local ICE = Color3.fromRGB(200, 214, 255) -- ice periwinkle (accent, Tier 4's third hue)
local NAVY = Color3.fromRGB(14, 18, 54) -- deep-space navy (dark: haze, sky, outline shells)
local NAVY_MID = Color3.fromRGB(30, 40, 104)
local EMBER = Color3.fromRGB(255, 204, 150) -- comet-head ember (complement)
local TINT = { emissive = BLUE, core = CORE, dark = NAVY }
local ICETINT = { emissive = ICE, core = CORE, dark = NAVY }

-- Channel map: anatomical performance channel -> AtlasPetRig group (weasel recipe). A rebuilt rig edits only this.
local CHANNELS = {
	spine = "Body",
	head = "Head",
	jaw = "FaceJaw",
	earL = "EarL",
	earR = "EarR",
	foreL = "ForeL",
	foreR = "ForeR",
	hindL = "HindL",
	hindR = "HindR",
	tail = "TailArc",
}

local casts = {} -- castId -> state
local tails = {} -- field id -> lingering tail (outlives its cast)
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, recent = {}, tails = 0, law11Faded = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; S48/audio-cues.md in scratch lists the cues) ─────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function S48.SetAudioHook(fn)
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

local function easeIn(x, p)
	return clamp01(x) ^ (p or 2)
end

local function window(t, a, b)
	return clamp01((t - a) / math.max(1e-3, b - a))
end

-- 1 inside [a, b], ramping in over `fin` and out over `fout`.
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

local function turn(direction, degrees)
	local a = rad(degrees or 0)
	return (direction * math.cos(a) + rightOf(direction) * math.sin(a)).Unit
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
		st.quality = "Reduced"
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

-- ── Folder and own parts ─────────────────────────────────────────────────────────────────────────
local PARK = CFrame.new(0, -4096, 0)
local propFolder
local function propParent()
	if not propFolder or not propFolder.Parent then
		propFolder = Workspace:FindFirstChild("S48Props")
		if not propFolder then
			propFolder = Instance.new("Folder")
			propFolder.Name = "S48Props"
			propFolder.Parent = Workspace
		end
	end
	return propFolder
end

local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder
local NEON, PLASTIC, ICEMAT = Enum.Material.Neon, Enum.Material.SmoothPlastic, Enum.Material.Ice

-- A plain anchored, non-colliding part owned by a cast (or a tail): destroyed with its owner.
local function plainPart(owner, shape, material, color, size, transparency)
	local p = Instance.new("Part")
	p.Shape = shape or BLOCK
	p.Material = material or NEON
	p.Color = color or CORE
	p.Size = size or Vector3.one
	p.Transparency = transparency or 0
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p.CFrame = PARK
	p.Name = "S48Part"
	p.Parent = propParent()
	table.insert(owner.own, p)
	return p
end

-- A cylinder (axis X) between two points with radius r.
local SEG_TURN = CFrame.Angles(0, math.pi / 2, 0)
local function segment(p, a, b, r)
	local d = b - a
	local len = d.Magnitude
	if len < 0.05 then
		p.CFrame = PARK
		return
	end
	p.Size = Vector3.new(len, 2 * r, 2 * r)
	p.CFrame = CFrame.lookAt((a + b) * 0.5, b) * SEG_TURN
end

local function destroyOwn(owner)
	for _, p in owner.own do
		p:Destroy()
	end
	table.clear(owner.own)
end

-- ── Kit stand-ins (soft-hero retrofit G03) ───────────────────────────────────────────────────────
-- newPart(..., kit) returns a stand-in with the Part fields the moves write (Size, CFrame, Transparency, Color,
-- Material) and read (Position), forwarded to a pooled kit mesh fitted to the same box, or to soft haze lobes. No call
-- site's motion changes. Without the pool, MeshKit or the soft field it is the old plain Part.
--   orb      SphereShell (Neon)                       beam   BeamCylinder along the box's long axis
--   spike    SpikeSingle along the long axis          shard  Shard along the long axis
--   boulder  BoulderAngular (Ice material)            pane   GlassPane, the box's Z its thickness
--   haze     navy smoke lobes along the long axis (soft volume)
local KIT_MESH = { orb = "SphereShell", beam = "BeamCylinder", spike = "SpikeSingle", shard = "Shard", boulder = "BoulderAngular", pane = "GlassPane" }

local function ownerQuality(owner)
	if owner.quality then
		return owner.quality
	end
	return if player and player:GetAttribute("ReducedEffects") == true then "Reduced" else "Full"
end

local function softField(owner)
	if owner.soft == nil then
		owner.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local floorY = owner.floorY
			local ok, field = pcall(Soft.New, {
				castId = owner.castId or owner.poolId or ("S48" .. tostring(owner)),
				quality = ownerQuality(owner),
				speciesId = KIT_ID,
				floorY = floorY,
				warning = function(pos)
					local q = if floorY and pos.Y < floorY then Vector3.new(pos.X, floorY, pos.Z) else pos
					if Ground and Ground.WarningFactor then
						local ok2, k = pcall(Ground.WarningFactor, q, true)
						if ok2 and type(k) == "number" then
							return k
						end
					end
					return 1
				end,
				onError = function(err)
					stats.errors += 1
					stats.lastError = "soft: " .. tostring(err)
				end,
			})
			owner.soft = ok and field or false
		end
	end
	return owner.soft or nil
end

local function softFlush(owner, t)
	if owner.soft then
		local ok, err = pcall(Soft.Flush, owner.soft, t)
		if not ok then
			noteError(err)
		end
	end
end

local function softEnd(owner)
	if owner.soft then
		pcall(Soft.End, owner.soft)
		owner.soft = false
	end
end

-- The box's longest axis turned onto local Y (kit meshes with a long axis stand along Y).
local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

local HAZE_STYLE = { name = "haze", alpha = 0.45 } -- a see-through navy, as the old half-clear haze was
local Stand = {}
local FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }

local function standApply(self)
	local d = rawget(self, "_d")
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	if d.kit == "haze" then
		local field = softField(d.owner)
		if not field or t >= 0.995 or cf == PARK then
			return
		end
		local lcf, lsize = longY(cf, size)
		local r = math.max(lsize.X, lsize.Z) * 0.4
		local n = math.clamp(math.floor(lsize.Y / (2 * r) + 0.5), 1, 6)
		r = math.max(r, lsize.Y / (2 * n))
		local alpha = clamp01(1.5 * (1 - t)) -- the old haze was at least half clear: opacity 0..0.5 -> lobe alpha 0..0.75
		d.lobes = d.lobes or {}
		for i = 1, n do
			local tok = d.lobes[i]
			if not tok then
				-- One group per haze (style "haze"): births stay inside this haze's own bounds, not every haze's.
				tok = Soft.Lobe(field, d.Color, false, nil, HAZE_STYLE, d)
				d.lobes[i] = tok
			end
			Soft.Place(tok, (lcf * CFrame.new(0, ((i - 0.5) / n - 0.5) * lsize.Y, 0)).Position, r, alpha)
		end
		return
	end
	local h = d.h
	if h.released then
		return
	end
	if t >= 0.995 or cf == PARK then
		h:SetTransparency(1)
		return
	end
	local name = KIT_MESH[d.kit]
	local mcf, msize = cf, size
	if d.kit == "orb" then
		local s = math.max(size.X, size.Y, size.Z)
		msize = Vector3.one * s * 1.02
	elseif d.kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z)
		msize = Vector3.new(w * 1.05, msize.Y, w * 1.05)
	elseif d.kit == "spike" or d.kit == "shard" then
		mcf, msize = longY(cf, size)
	elseif d.kit == "pane" then
		msize = Vector3.new(size.X, size.Y, math.max(0.3, size.Z))
	end
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(name, msize)))
	h:SetTransparency(t)
end

Stand.__index = function(self, k)
	local d = rawget(self, "_d")
	if k == "Position" then
		return d.CFrame.Position
	elseif FIELDS[k] then
		return d[k]
	end
	return Stand[k]
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not FIELDS[k] then
		return
	end
	if d[k] == v and not (d.kit == "haze" and k == "Transparency") then
		return -- a haze places its lobes on every Transparency write (each frame), the meshes only on a change
	end
	d[k] = v
	if d.h and not d.h.released then
		if k == "Color" then
			d.h.Part.Color = v
			return
		elseif k == "Material" then
			-- A pane stays Neon: the frozen wall reads by its colour (blue to ice); Ice on the thin kit pane reads hollow.
			d.h.Part.Material = if d.kit == "pane" and v ~= PLASTIC then NEON else v
			return
		end
	end
	standApply(self)
end

function Stand.Destroy(self)
	local d = rawget(self, "_d")
	if d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
	if d.lobes then
		for _, tok in d.lobes do
			pcall(Soft.Place, tok, d.CFrame.Position, 0.1, 0)
		end
	end
end

local function newPart(owner, shape, material, color, size, transparency, kit)
	if kit == "haze" then
		-- A half-clear navy haze slab or tube behind a hero (law 5's dark) is a panes item, not smoke: smoke sprites
		-- drew over the comets and the wall (r1-r3), and navy Glass read black (r4). The kit pane or cylinder in the
		-- old SmoothPlastic navy, set after the pool's acquire, at the same transparency.
		kit = if shape == CYL then "beam" else "pane"
		material = PLASTIC
	end
	if kit and MeshKit then
		local d = { owner = owner, kit = kit, Size = size or Vector3.one, CFrame = PARK, Transparency = transparency or 0,
			Color = color or CORE, Material = material or NEON }
		if kit == "haze" then
			if not softField(owner) then
				return plainPart(owner, shape, material, color, size, transparency)
			end
		elseif Pool then
			local name = KIT_MESH[kit]
			local energy = MeshKit.Get(name) and MeshKit.Get(name).kind == "energy"
			local ok, h = pcall(Pool.Acquire, name, {
				castId = owner.poolId or owner.castId or ("S48" .. tostring(owner)),
				quality = ownerQuality(owner),
				lifetime = 40,
				cframe = PARK,
				color = d.Color,
				material = if energy then (if material == NEON then NEON else Enum.Material.Glass) else Enum.Material.SmoothPlastic,
				transparency = transparency,
				outline = if kit == "boulder" then "highlight" else false,
			})
			if not ok or not h then
				stats.meshDenied += 1
				return plainPart(owner, shape, material, color, size, transparency)
			end
			d.h = h
			h.Part.Material = if kit == "pane" and d.Material ~= PLASTIC then NEON else d.Material
			h.Part.Color = d.Color
			h:SetTransparency(1)
		else
			return plainPart(owner, shape, material, color, size, transparency)
		end
		local self = setmetatable({ _d = d }, Stand)
		table.insert(owner.own, self)
		return self
	end
	return plainPart(owner, shape, material, color, size, transparency)
end

-- ── Pooled hero meshes ───────────────────────────────────────────────────────────────────────────
local function mesh(st, name, opts)
	if not Pool then
		return nil
	end
	opts = opts or {}
	opts.castId = st.poolId or st.castId
	opts.quality = st.quality
	opts.lifetime = opts.lifetime or 14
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
	opts.castId = st.poolId or st.castId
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

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

local LIB = "Cometrail" -- species Niagara library (S48CometrailNiagara, registered at module start)
-- The species bake when it is loaded, else the nearest shared bake (so the move still reads before the take lands).
local FALLBACK = {
	CometBurst = { "Impact", "ImpactFlash" },
	FrostFan = { "Impact", "RubbleSpray" },
	ImpactColumn = { "Impact", "DustColumn" },
	NeedleWall = { "Energy", "SparkShower" },
}
local function speciesBurst(st, effect, opts)
	if Species and Species[effect] then
		return burst(st, LIB, effect, opts)
	end
	local f = FALLBACK[effect]
	if f then
		return burst(st, f[1], f[2], opts)
	end
	return nil
end

local function cameraFacing(position)
	local camera = Workspace.CurrentCamera
	if not camera then
		return CFrame.new(position)
	end
	return CFrame.lookAt(position, Vector3.new(camera.CFrame.Position.X, position.Y, camera.CFrame.Position.Z))
end

-- ── Law 11 (S13's per-part pass; B7 column test) ─────────────────────────────────────────────────
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" })

local function bottomOf(part)
	local cf, s = part.CFrame, part.Size
	local hy = math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z
	return math.min(part.Position.Y - hy * 0.5, part.Position.Y - s.Y * 0.5)
end

local function law11Factor(p, floorY)
	if floorY and p.Y < floorY then
		p = Vector3.new(p.X, floorY, p.Z)
	end
	if not (Ground and Ground.WarningFactor) then
		return 1
	end
	local ok, f = pcall(Ground.WarningFactor, p, true)
	return if ok and type(f) == "number" then f else 1
end

local function warningOpacity(position)
	return law11Factor(position, nil)
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	local part = h.Part
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		f = law11Factor(part.Position, floorY)
		local sx, sz = part.Size.X * 0.35, part.Size.Z * 0.35
		if f >= 1 and (sx > 2 or sz > 2) then
			local cf = part.CFrame
			for _, o in { Vector3.new(sx, 0, 0), Vector3.new(-sx, 0, 0), Vector3.new(0, 0, sz), Vector3.new(0, 0, -sz) } do
				f = math.min(f, law11Factor(cf * o, floorY))
			end
		end
	end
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

local function law11Pass(owner)
	local floorY = owner.floorY or 0
	for h in owner.meshes or {} do
		law11Handle(h, floorY)
	end
	for _, part in owner.own do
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

-- A skinned rig's socket is a Bone: its posed frame is TransformedWorldCFrame (WorldCFrame is its rest frame).
local function socketFrame(socket)
	return if socket:IsA("Bone") then socket.TransformedWorldCFrame else socket.WorldCFrame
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
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		return model and model.PrimaryPart and model.PrimaryPart.CFrame
	end
	local _, _, root = avatarParts(st.userId)
	return root and root.CFrame
end

local function floorBelow(position)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { propParent() }
	for _, name in { "EchowingCompanions", "VfxMeshPool", "AbilityFlipbookFx", "AbilityReactionLocal" } do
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

-- The point the comet tail leaves the caster: the stoat's tail tip (pet) or the casting hand (avatar).
local function tailTip(st)
	if st.kind == "pet" then
		local model = st.model
		if not model or not model.Parent then
			model = companionModel(st.userId)
			st.model = model
		end
		local art = model and model:FindFirstChild("BlockArt")
		local tail = art and art:FindFirstChild(CHANNELS.tail)
		if tail and model.PrimaryPart then
			local best, bestD = nil, -1
			local root = model.PrimaryPart.Position
			for _, piece in tail:GetChildren() do
				if piece:IsA("BasePart") then
					local d = (piece.Position - root).Magnitude
					if d > bestD then
						best, bestD = piece, d
					end
				end
			end
			if best then
				return best.Position
			end
		end
		local root = casterRoot(st)
		return if root then root * Vector3.new(0, 1.2, 4) else nil
	end
	local _, hand = avatarParts(st.userId)
	return hand and hand.Position
end

local function handOrOrigin(st)
	if st.kind == "pet" then
		local socket = findAttachment(st.model or companionModel(st.userId), "CastOrigin")
		if socket then
			return socketFrame(socket).Position
		end
		local root = casterRoot(st)
		return root and (root.Position + UP)
	end
	local _, hand = avatarParts(st.userId)
	return hand and hand.Position
end

-- ── Cast performance: the AtlasPetRig body ───────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift, dart or spin the whole body. Model axes: -Z forward, +X right. Positive pitch
-- raises the front of a group (nose up, foreleg forward); positive yaw turns it left. The stoat's tail points +Z, so a
-- tail yaw swings it sideways and a negative tail pitch lifts it.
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

-- Pose accumulator keyed by channel: pose(motion, "tail", cframe, weight).
local function pose(motion, channel, cf, w)
	if w <= 0.001 then
		return
	end
	local name = CHANNELS[channel] or channel
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion[name] = if motion[name] then motion[name] * part else part
end

local function rootAdd(motion, cf, w)
	if w <= 0.001 then
		return
	end
	local part = CFrame.identity:Lerp(cf, math.min(w, 1.5))
	motion.root = if motion.root then motion.root * part else part
end

-- Phase weights for a strike: load over the wind-up, strike through release, recover after.
local function strikeWeights(t, w0, r, ext, rec)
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
		movement = kit.movement,
		origin = payload.origin,
		direction = unitFlat(payload.direction or (payload.aim and payload.origin and (payload.aim - payload.origin)) or -Vector3.zAxis),
		aim = payload.aim,
		meshes = {},
		own = {},
		flips = {},
		layers = {},
		quality = "Full",
		started = clockOf(payload.castId),
	}
	if typeof(kit.footprint) == "table" and typeof(kit.footprint.direction) == "Vector3" then
		st.direction = unitFlat(kit.footprint.direction, st.direction)
	end
	local base = (typeof(st.origin) == "Vector3" and st.origin) or (typeof(kit.footprint) == "table" and kit.footprint.origin) or Vector3.zero
	st.floorY = floorBelow(base).Y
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
	destroyOwn(st)
	softEnd(st)
	casts[st.castId] = nil
end

-- Footprint part placed by the server for a kit part.
local function partFootprint(st, part)
	local fp = st.footprint
	if type(fp) ~= "table" then
		return nil
	end
	if fp.parts then
		return fp.parts[part.source or part.index]
	end
	return fp
end

local function partCentre(st, part)
	local fp = partFootprint(st, part)
	return if fp and typeof(fp.origin) == "Vector3" then fp.origin else (st.aim or st.origin or Vector3.zero)
end

-- ── Shared pieces ────────────────────────────────────────────────────────────────────────────────
-- A comet: a white-hot head with an ember heart, an ice halo, a tapering tail of three segments (white -> ice ->
-- cobalt) and a deep navy haze behind the tail (law 5's dark, alpha-blended). Call c:Set(head, tailDir, length, k).
local Comet = {}
Comet.__index = Comet

-- `lite` (legacy29 p2, 11 Dec; E's twenty-comet shower inside the pool's 120 Full / 50 Reduced per cast): a head orb,
-- an ice halo (Full), one SpikeSingle tail tapering from the head to its end, and the navy haze only when `haze`. No
-- ember heart. Reduced lite comets carry no halo.
local function newComet(owner, scale, reduced, lite, haze)
	local self = setmetatable({ owner = owner, scale = scale or 1, reduced = reduced, lite = lite }, Comet)
	if lite then
		self.head = newPart(owner, BALL, NEON, CORE, Vector3.one * 2.4 * self.scale, 1, "orb")
		self.halo = if reduced then nil else newPart(owner, BALL, NEON, ICE, Vector3.one * 4 * self.scale, 1, "orb")
		self.segs = { newPart(owner, BLOCK, NEON, BLUE, Vector3.one, 1, "spike") } -- r3: cobalt (ice read grey-white)
		self.haze = if haze then newPart(owner, CYL, PLASTIC, NAVY, Vector3.one, 1, "haze") else nil
		return self
	end
	self.head = newPart(owner, BALL, NEON, CORE, Vector3.one * 2.4 * self.scale, 1, "orb")
	self.heart = newPart(owner, BALL, NEON, EMBER, Vector3.one * 1.2 * self.scale, 1, "orb")
	self.halo = newPart(owner, BALL, NEON, ICE, Vector3.one * 4 * self.scale, 1, "orb") -- kept at Reduced: part of the comet silhouette
	self.segs = {
		newPart(owner, CYL, NEON, CORE, Vector3.one, 1, "beam"),
		newPart(owner, CYL, NEON, ICE, Vector3.one, 1, "beam"),
		newPart(owner, CYL, NEON, BLUE, Vector3.one, 1, "beam"),
	}
	self.haze = newPart(owner, CYL, PLASTIC, NAVY, Vector3.one, 1, "haze")
	return self
end

-- Write sinks for pieces a budgeted cast does not draw (E's Reduced even comets, its crystal cores).
local NULL_PART = setmetatable({}, { __newindex = function() end })
local NULL_COMET = { Set = function() end }

-- head: world position; back: unit vector from the head along the tail; length: tail length; alpha: 0..1 visibility.
function Comet:Set(head, back, length, alpha, glow)
	local s = self.scale
	local a = clamp01(alpha)
	if a <= 0.01 then
		for _, p in { self.head, self.heart or false, self.halo or false, self.segs[1], self.segs[2] or false, self.segs[3] or false, self.haze or false } do
			if p then
				p.Transparency = 1
			end
		end
		return
	end
	local g = glow or 1
	self.head.Size = Vector3.one * 2.4 * s * (0.8 + 0.4 * g)
	self.head.CFrame = CFrame.new(head)
	self.head.Transparency = 1 - a
	if self.heart then
		self.heart.CFrame = CFrame.new(head - back * 0.3 * s)
		self.heart.Transparency = 1 - a
	end
	if self.halo then
		self.halo.Size = Vector3.one * 4.2 * s * (0.8 + 0.4 * g)
		self.halo.CFrame = CFrame.new(head)
		self.halo.Transparency = 1 - a * 0.42
	end
	if self.lite then
		-- One tapering spike: base (wide, 2 x scale) at the head, tip at the tail's end (r3: the r2 order drew the
		-- tip at the head).
		local tail = self.segs[1]
		if length > 0.3 then
			segment(tail, head, head + back * length, 1.0 * s)
			tail.Transparency = 1 - a
		else
			tail.Transparency = 1
		end
		if self.haze then
			segment(self.haze, head + back * length * 0.08, head + back * length * 0.92, 2.6 * s)
			self.haze.Transparency = 1 - a * 0.5
		end
		return
	end
	local cuts = { 0, 0.18, 0.5, 1 }
	local radii = { 1.25, 0.95, 0.6 }
	for i, p in self.segs do
		local p0 = head + back * length * cuts[i]
		local p1 = head + back * length * cuts[i + 1]
		segment(p, p0, p1, radii[i] * s)
		p.Transparency = 1 - a * (1 - 0.18 * (i - 1))
	end
	segment(self.haze, head + back * length * 0.08, head + back * length * 0.92, 2.6 * s)
	self.haze.Transparency = 1 - a * 0.5
end

-- A standing ice crescent (CrescentThin pooled, rotated upright, bulge up): its tips on the floor at `at`, chord across
-- `facing`'s right, `height` tall. A white core crescent rides inside and a navy haze crescent stands behind.
local function crescentFrame(at, facing, height, chord, lean, spin)
	-- Tips sit 0.31 x depth above the pivot when upright (CrescentThin anchors: tip z_rel -0.134 of native Z 0.4315).
	local f = unitFlat(facing)
	local base = CFrame.lookAlong(at, f) * CFrame.Angles(0, rad(spin or 0), 0) * CFrame.Angles(rad(lean or 0), 0, 0)
	return base * CFrame.new(0, -0.31 * height, 0) * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(chord, chord * 0.04, height)
end

-- A release splash: `count` ice shards burst out of `at` along `dir` (or all round), arc and fade within `life` s, with
-- a white flash ring. The abrupt release front of R and F.
local function splashLayer(st, at, dir, count, speed, t0, life)
	local shards = {}
	for i = 1, count do
		local a = (i / count) * TAU + hash(i * 1.3) * 0.4
		local out = Vector3.new(math.cos(a), 0, math.sin(a))
		if dir then
			out = (out * 0.55 + dir * 0.75).Unit
		end
		shards[i] = { out = out, lift = 0.6 + 0.8 * hash(i * 2.7), sp = speed * (0.6 + 0.6 * hash(i * 3.9)),
			part = newPart(st, BLOCK, if i % 3 == 0 then NEON else ICEMAT, if i % 3 == 0 then CORE else ICE, Vector3.new(0.7, 1.8, 0.5), 1, "shard") }
	end
	local ring = mesh(st, "ShockDisc", { material = NEON, color = CORE, outline = false })
	return function(t)
		if t < t0 then
			hide(ring)
			return true
		end
		local k = window(t, t0, t0 + life)
		for _, sh in shards do
			local p = at + sh.out * sh.sp * life * easeOut(k, 2) + UP * (1 + sh.lift * 9 * 4 * k * (1 - k))
			sh.part.CFrame = CFrame.new(p) * CFrame.Angles(k * 8 + sh.lift, k * 5, k * 3)
			sh.part.Transparency = clamp01((k - 0.6) / 0.4)
		end
		if ring then
			local r = 1 + 7 * easeOut(k, 2.5)
			ring:SetSize(Vector3.new(2 * r, 0.4, 2 * r))
			ring:PivotTo(CFrame.new(at + UP * 0.1))
			ring:SetTransparency(clamp01(k * 1.2))
		end
		stamp(st, "releaseSplash", 1 - k)
		if k >= 1 then
			free(st, ring)
			return false
		end
		return true
	end
end

-- ── Move scripts ─────────────────────────────────────────────────────────────────────────────────
local Moves = {}

-- A darting comet streak: from the caster's tail tip / hand to `to`, between t0 and t1, then gone.
local function dartLayer(st, to, t0, t1, scale)
	local c = newComet(st, scale or 0.6, st.quality == "Reduced")
	local from
	addLayer(st, function(t)
		if t < t0 then
			from = tailTip(st) or handOrOrigin(st) or from
			c:Set(Vector3.zero, UP, 0, 0)
			return true
		end
		from = from or (handOrOrigin(st) or to)
		local k = window(t, t0, t1)
		if k >= 1 then
			c:Set(Vector3.zero, UP, 0, 0)
			return t < t1 + 0.05
		end
		local head = from:Lerp(to, easeOut(k, 1.6)) + UP * (2.5 * math.sin(math.pi * k))
		local back = unitFlat(from - to, -st.direction)
		c:Set(head, (back + UP * 0.15).Unit, 3 + 9 * math.sin(math.pi * math.min(1, k * 1.2)), 1, 1)
		stamp(st, "dart", 1 - k)
		return true
	end)
end

-- The whip crescent: rises with a crack at t0, sweeps `sweep` degrees round its foot, holds and fades by t1.
local function whipLayer(st, at, facing, height, chord, t0, t1, sweep, color)
	local reduced = st.quality == "Reduced"
	local body = mesh(st, "CrescentThin", { material = NEON, color = color or ICE, outline = false })
	local core = mesh(st, "CrescentThin", { material = NEON, color = CORE, outline = false })
	local echo = mesh(st, "CrescentThin", { material = NEON, color = BLUE, outline = false })
	local haze = newPart(st, BLOCK, PLASTIC, NAVY, Vector3.one, 1, "haze")
	local fired = false
	return function(t)
		if t < t0 then
			hide(body)
			hide(core)
			hide(echo)
			return true
		end
		if not fired then
			fired = true
			cue("WhipCrack", st, at)
			speciesBurst(st, "FrostFan", { at = CFrame.new(at), direction = unitFlat(facing), size = height * 1.7, lifetime = 0.6, color = ICETINT })
			burst(st, "Energy", "SparkShower", { at = CFrame.new(at + UP * height * 0.6), size = height * 0.9, lifetime = 0.4, color = ICETINT })
			burst(st, "Energy", "Starburst", { at = cameraFacing(at + UP * height * 0.75), size = height * 1.4, lifetime = 0.3, color = ICETINT })
		end
		local k = window(t, t0, t1)
		local rise = easeOut(window(t, t0, t0 + 0.07), 2)
		local sw = (sweep or 40) * (easeOut(window(t, t0, t0 + 0.14), 2) - 0.5)
		local h = math.max(0.5, height * (0.35 + 0.65 * rise))
		local cf, size = crescentFrame(at, facing, h, chord * (0.7 + 0.3 * rise), -8, sw)
		local fade = clamp01((k - 0.45) / 0.55) ^ 1.3
		if body then
			body:SetSize(size)
			body:PivotTo(cf)
			body:SetTransparency(fade)
		end
		if core then
			local cf2, size2 = crescentFrame(at, facing, h * 0.9, chord * 0.74 * (0.7 + 0.3 * rise), -8, sw)
			core:SetSize(size2 * Vector3.new(1, 1.6, 1))
			core:PivotTo(cf2)
			core:SetTransparency(clamp01(fade * 1.3))
		end
		if echo then
			-- A second, cobalt crescent a beat behind and lower: the tail's own crack separating from the hero.
			local lag = easeOut(window(t, t0 + 0.03, t0 + 0.12), 2)
			local cf3, size3 = crescentFrame(at - unitFlat(facing) * 2.2, facing, h * 0.78 * lag + 0.3, chord * 1.12 * (0.6 + 0.4 * lag), -14, sw * 0.6)
			echo:SetSize(size3 * Vector3.new(1, 1.4, 1))
			echo:PivotTo(cf3)
			echo:SetTransparency(clamp01(0.15 + fade))
		end
		if haze then
			haze.Size = Vector3.new(chord * 0.85, h * 0.85, 0.4)
			haze.CFrame = CFrame.lookAlong(at + UP * h * 0.45 + unitFlat(facing) * 0.8, unitFlat(facing)) * CFrame.Angles(0, rad(sw), 0)
			haze.Transparency = 1 - 0.5 * (1 - fade)
		end
		stamp(st, "whipCrescent", h * (1 - fade))
		if k >= 1 then
			free(st, body)
			free(st, core)
			free(st, echo)
			if haze then
				haze.Transparency = 1
			end
			return false
		end
		return true
	end
end

-- M1 · Comet paw. Beats 1-3: the stoat darts a pass (its own body) and a comet streak crosses the footprint; the tail
-- whips round behind it as an ice crescent 10 tall. Beat 4 (finisher): a real 10-stud dash and a full whip of the tail,
-- three crescents 14 tall round the dash end and a floor ring.
function Moves.M1(st)
	local beat = st.beat or 1
	local fp = st.footprint or {}
	local origin = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local side = if beat == 1 then -1 elseif beat == 3 then 1 else 0
	if not st.finisher then
		local reach = if fp.kind == "lane" then (fp.length or 42) * 0.55 elseif fp.kind == "fan" then (fp.radius or 24) * 0.55 else 12
		local at = floorBelow(origin + dir * reach)
		local facing = turn(dir, side * 25)
		dartLayer(st, at + UP * 1.5, st.releaseAt - 0.02, st.contactAt + 0.02, 0.55)
		addLayer(st, whipLayer(st, at, facing, 11, if fp.kind == "lane" then 17 else 22, st.contactAt, st.contactAt + 0.34, side * 60 + (if side == 0 then 35 else 0)))
		st.perform = function(t, motion)
			local load, strike, recover = strikeWeights(t, st.windupAt, st.releaseAt, 0.1, 0.18)
			local s = if side == 0 then 1 else side
			rootAdd(motion, CFrame.new(-s * 1.2 * strike, 0.4 * strike, -3.2 * strike), 1)
			rootAdd(motion, rot(-6 * load, s * 24 * strike, 0), 1)
			pose(motion, "spine", rot(-8, 0, 0), load)
			pose(motion, "spine", rot(6, s * 16, 0), strike)
			pose(motion, "head", rot(-14, 0, 0), load)
			pose(motion, "head", rot(10, -s * 12, 0), strike)
			pose(motion, "fore" .. (if s > 0 then "R" else "L"), rot(46, 0, 0), strike)
			pose(motion, "fore" .. (if s > 0 then "L" else "R"), rot(-20, 0, 0), strike)
			pose(motion, "hindL", rot(-30, 0, 0), strike)
			pose(motion, "hindR", rot(-30, 0, 0), strike)
			-- The whip: tail loads to one side, cracks across to the other.
			pose(motion, "tail", rot(-20, s * 50, 0), load)
			pose(motion, "tail", rot(-28, -s * 80, 0), strike)
			pose(motion, "tail", rot(0, -s * 20, 0), recover * (1 - recover))
		end
		return
	end
	-- Finisher: dash and whip round.
	local centre = floorBelow(origin)
	local whipAt = st.contactAt
	for i = 0, 2 do
		local a = i * 120
		local facing = turn(dir, a)
		addLayer(st, whipLayer(st, centre + facing * 7.5, facing, 14.5, 15, whipAt + i * 0.03, whipAt + 0.48, 70, if i == 0 then ICE else BLUE_HOT))
	end
	local ring = mesh(st, "ShockDisc", { material = NEON, color = ICE, outline = false })
	local dash = st.movement
	local from = (type(dash) == "table" and typeof(dash.from) == "Vector3") and floorBelow(dash.from) or floorBelow(centre - dir * 10)
	addLayer(st, splashLayer(st, from, dir, if st.quality == "Reduced" then 8 else 22, 22, st.releaseAt, 0.35))
	dartLayer(st, centre + UP * 1.5, st.releaseAt, st.contactAt, 0.85)
	addLayer(st, function(t)
		if t < whipAt then
			hide(ring)
			return true
		end
		local k = window(t, whipAt, whipAt + 0.45)
		local r = 4 + 11 * easeOut(k, 2.4)
		if ring then
			ring:SetSize(Vector3.new(2 * r, 0.5, 2 * r))
			ring:PivotTo(CFrame.new(centre + UP * 0.12))
			ring:SetTransparency(clamp01(k ^ 1.5))
		end
		if t < whipAt + 0.02 and not st.finFired then
			st.finFired = true
			burst(st, "Energy", "Starburst", { at = cameraFacing(centre + UP * 4), size = 14, lifetime = 0.35, color = ICETINT })
			cue("WhipRing", st, centre)
		end
		stamp(st, "finRing", r * (1 - k))
		if k >= 1 then
			free(st, ring)
			return false
		end
		return true
	end)
	st.perform = function(t, motion)
		local load, strike, recover = strikeWeights(t, st.windupAt, st.releaseAt, 0.2, 0.25)
		local spin = easeOut(window(t, st.releaseAt + 0.08, st.contactAt + 0.25), 2) * 360
		rootAdd(motion, CFrame.new(0, 0.8 * strike, 0) * rot(0, spin, 0), 1)
		pose(motion, "spine", rot(-12, 0, 0), load)
		pose(motion, "head", rot(-18, 0, 0), load)
		pose(motion, "head", rot(8, 20, 0), strike)
		pose(motion, "foreL", rot(40, 0, 0), strike)
		pose(motion, "foreR", rot(40, 0, 0), strike)
		pose(motion, "hindL", rot(-34, 0, 0), strike)
		pose(motion, "hindR", rot(-34, 0, 0), strike)
		pose(motion, "tail", rot(-10, 70, 0), load)
		pose(motion, "tail", rot(-30, -90, 0), strike)
		pose(motion, "tail", rot(-10, -30, 0), recover * (1 - recover))
	end
end

-- E · Comet shower. Wind-up: the stoat runs a tight circle, its tail drawing a ring of ice on the floor, then flings
-- the tail skyward as an ice spiral 36 tall. Twenty comets with 34-long tails streak down at a 32 degree slant onto
-- their server disc centres over 1.5 s; each lands in a CometBurst with a frost disc and an ice crystal.
function Moves.E(st)
	local reduced = st.quality == "Reduced"
	local fp = st.footprint or {}
	local root = casterRoot(st)
	local casterPos = floorBelow((root and root.Position) or st.origin or Vector3.zero)
	local dir = st.direction
	-- 1. The ring the circle run draws, and the skyward spiral.
	local ringH = mesh(st, "RingTorus", { material = NEON, color = ICE, outline = false })
	local spiral = mesh(st, "HelixRibbon", { material = NEON, color = ICE, outline = false })
	local spiralCore = mesh(st, "HelixRibbon", { material = NEON, color = CORE, outline = false })
	local spiralHaze = if reduced then nil else newPart(st, CYL, PLASTIC, NAVY, Vector3.one, 1, "haze")
	local flungAt = st.releaseAt - 0.25
	addLayer(st, function(t)
		local runK = window(t, st.windupAt, flungAt)
		local ringA = envelope(t, st.windupAt, st.releaseAt + 0.5, 0.15, 0.4)
		if ringH then
			local r = 5.5
			ringH:SetSize(Vector3.new(2 * r, 0.6 + 0.4 * runK, 2 * r))
			ringH:PivotTo(CFrame.new(casterPos + UP * 0.2))
			ringH:SetTransparency(1 - ringA * (0.3 + 0.7 * runK))
		end
		local fling = window(t, flungAt, st.releaseAt + 0.05)
		local fly = window(t, st.releaseAt, st.releaseAt + 0.45)
		local h = 36 * easeOut(fling, 2)
		local alpha = envelope(t, flungAt, st.releaseAt + 0.45, 0.06, 0.35)
		local base = casterPos + UP * (14 * easeIn(fly, 1.6))
		for i, m in { spiral, spiralCore } do
			if m then
				local w = if i == 1 then 9 else 4.5
				m:SetSize(Vector3.new(w, math.max(0.5, h), w))
				m:PivotTo(CFrame.new(base + UP * h * 0.5) * CFrame.Angles(0, t * 9, 0))
				m:SetTransparency(1 - alpha * (if i == 1 then 0.95 else 1))
			end
		end
		if spiralHaze then
			segment(spiralHaze, base, base + UP * math.max(0.6, h * 0.95), 6)
			spiralHaze.Transparency = 1 - alpha * 0.45
		end
		stamp(st, "skywardSpiral", h * alpha)
		stamp(st, "circleRing", ringA)
		if t > st.releaseAt + 0.5 then
			free(st, ringH)
			free(st, spiral)
			free(st, spiralCore)
			return false
		end
		return true
	end)
	if not st.eFlash then
		st.eFlash = true
		addLayer(st, function(t)
			if t >= st.releaseAt then
				burst(st, "Energy", "Starburst", { at = cameraFacing(casterPos + UP * 34), size = 22, lifetime = 0.45, color = ICETINT })
				cue("TailFling", st, casterPos)
				return false
			end
			return true
		end)
	end
	-- 2. The comets: one per server part, landing on that part's disc centre at part.at. At release all twenty burst
	-- out of the top of the flung spiral and spread into a hanging shower over the field (22-27 studs up, 40 across,
	-- in frame at the follow camera), each with its tail pointing back up its own line; then each streaks down that
	-- line (about 35 degrees off vertical) onto its disc. The landed tail stands about 27 studs tall.
	local right = rightOf(dir)
	local FALL = 0.28
	local TAIL_LEN = 40
	local spiralTop = casterPos + UP * 22
	local sum, nParts = Vector3.zero, 0
	for _, part in st.parts do
		sum += partCentre(st, part)
		nParts += 1
	end
	local target = floorBelow(if nParts > 0 then sum / nParts else (st.aim or casterPos + dir * 30))
	-- Hang the shower just under the top of the follow camera's frame above the target (gate run 2: at 22-27 studs it
	-- sat above the frame for a target 14 studs out).
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else casterPos - dir * 24 + UP * 10
	local camDist = flat(target - camPos).Magnitude
	local hangY = math.clamp(camPos.Y - target.Y + camDist * math.tan(rad(13)) - 3, 11, 26)
	for i, part in st.parts do
		local land = floorBelow(partCentre(st, part))
		local at = part.at or st.contactAt
		local u0 = (i - 1) / math.max(1, nParts - 1)
		local cloudPos = target + right * ((u0 * 2 - 1) * 26 + (hash(i * 2.1) - 0.5) * 6) + dir * (2 + hash(i * 4.3) * 14) + UP * (hangY - 4 * hash(i * 5.9))
		local back = (cloudPos - land).Unit
		local skyStart = cloudPos
		-- Pool budget (legacy29 p2, 11 Dec): Full 5 meshes a comet (+ the navy haze on odd ones), 114 with the spiral;
		-- Reduced draws every comet as head + tail and a frost disc on every fourth part, 48 (r2's odd-only shower read
		-- empty). No crystal core spike; no crystals at Reduced.
		local comet = newComet(st, 1.85, reduced, true, not reduced and i % 2 == 1)
		local disc = if reduced and i % 4 ~= 1 then nil else mesh(st, "ShockDisc", { material = NEON, color = ICE, outline = false })
		local crystal = if reduced then NULL_PART else newPart(st, BLOCK, ICEMAT, ICE, Vector3.one, 1, "boulder")
		local crystalCore = NULL_PART
		local landed = false
		local tilt = rot(hash(i) * 30 - 15, hash(i * 3) * 360, hash(i * 7) * 30 - 15)
		addLayer(st, function(t)
			local t0 = math.max(st.releaseAt + 0.03, at - FALL)
			if t < st.releaseAt then
				comet:Set(Vector3.zero, UP, 0, 0)
				crystal.Transparency, crystalCore.Transparency = 1, 1
				hide(disc)
				return true
			end
			if t < t0 then
				-- The shower hangs: out of the spiral top to its place, then a slow shimmer, tail up its line.
				local spread = easeOut(window(t, st.releaseAt, st.releaseAt + 0.3), 2.2)
				local head = spiralTop:Lerp(cloudPos, spread) + UP * (0.6 * math.sin(t * 5 + i))
				comet:Set(head, back, 8 + 6 * spread, 1, 0.85)
				hide(disc)
				stamp(st, "cometShower", 1)
				return true
			end
			local k = window(t, t0, at)
			if k < 1 then
				local head = skyStart:Lerp(land, easeIn(k, 1.15))
				local len = math.min(TAIL_LEN, (head - skyStart).Magnitude + 12)
				comet:Set(head, back, len, 1, 1)
				stamp(st, "comets", 1)
			else
				if not landed then
					landed = true
					if not reduced or i % 2 == 1 then
						speciesBurst(st, "CometBurst", { at = CFrame.new(land), size = 26, lifetime = 0.8, color = ICETINT })
					end
					if i == 1 or i == #st.parts then
						burst(st, "Impact", "ShockRingGround", { at = CFrame.new(land), size = 26, lifetime = 0.6, color = ICETINT })
					end
					cue("CometLand", st, land)
				end
				-- The tail drains into the impact: it holds its full slant for 0.12 s (the landed streak reads as the
				-- comet's height), then shortens into the floor.
				local d = window(t, at + 0.12, at + 0.4)
				local len = TAIL_LEN * (1 - easeIn(d, 1.4))
				comet:Set(land + UP * 0.6, back, len, 1 - d, 1.3 - d)
				stamp(st, "landedTail", len * back.Y)
			end
			-- Frost disc and crystal at the landing point.
			local after = t - at
			if after >= 0 then
				local dk = window(t, at, at + 0.9)
				if disc then
					local r = 2 + 6 * easeOut(window(t, at, at + 0.25), 2)
					disc:SetSize(Vector3.new(2 * r, 0.4, 2 * r))
					disc:PivotTo(CFrame.new(land + UP * 0.1))
					disc:SetTransparency(clamp01(dk ^ 1.6))
				end
				local grow = easeOut(window(t, at, at + 0.1), 2)
				local sink = easeIn(window(t, at + 0.7, at + 1.0), 2)
				local h = 7 * grow * (1 - sink)
				crystal.Size = Vector3.new(3, math.max(0.1, h), 3)
				crystal.CFrame = CFrame.new(land + UP * (h * 0.5 - 0.3)) * tilt
				crystal.Transparency = if h > 0.1 then 0.05 else 1
				crystalCore.Size = Vector3.new(1.1, math.max(0.1, h * 1.05), 1.1)
				crystalCore.CFrame = crystal.CFrame
				crystalCore.Transparency = if h > 0.1 then 0 else 1
				if t > at + 1.0 then
					free(st, disc)
					crystal.Transparency, crystalCore.Transparency = 1, 1
					comet:Set(Vector3.zero, UP, 0, 0)
					return false
				end
			end
			return true
		end)
	end
	-- 3. Performance: the circle run, the fling, and up on the hind legs watching the shower.
	st.perform = function(t, motion)
		local run = window(t, st.windupAt, flungAt)
		local a = run * TAU * 1.0
		local fling = smooth(window(t, flungAt, st.releaseAt + 0.05))
		local watch = smooth(window(t, st.releaseAt, st.releaseAt + 0.3)) * (1 - smooth(window(t, st.tailUntil - 0.5, st.tailUntil)))
		local circling = run * (1 - fling)
		rootAdd(motion, CFrame.new(math.sin(a) * 2.2 * circling, 0, (math.cos(a) - 1) * 2.2 * circling) * rot(0, -math.deg(a) * circling, 0), 1)
		local gait = math.sin(t * 34) * circling
		pose(motion, "foreL", rot(40 * gait, 0, 0), 1)
		pose(motion, "foreR", rot(-40 * gait, 0, 0), 1)
		pose(motion, "hindL", rot(-40 * gait, 0, 0), 1)
		pose(motion, "hindR", rot(40 * gait, 0, 0), 1)
		pose(motion, "spine", rot(0, 18, -10), circling)
		pose(motion, "tail", rot(-50, 0, 0), fling * (1 - watch))
		-- Up on the hind legs, head up, forepaws raised, tail streaming up.
		motion.rootPivot = Vector3.new(0, 0, 2)
		rootAdd(motion, CFrame.new(0, 0.8 * watch, 0) * rot(38 * watch, 0, 0), 1)
		pose(motion, "head", rot(30, 0, 0), watch)
		pose(motion, "foreL", rot(70, 0, -10), watch)
		pose(motion, "foreR", rot(70, 0, 10), watch)
		pose(motion, "tail", rot(-35, 0, 0), watch)
		pose(motion, "earL", rot(0, 0, 20), watch)
		pose(motion, "earR", rot(0, 0, -20), watch)
	end
end

-- F · Long tail. One sprint down the lane; the tail stretches behind the runner as a blue-white ribbon and, as it
-- skids, whips on ahead of it to the end of the lane, 14 tall (in front of the follow camera, where it reads); it
-- freezes solid in the travel beat and shatters on the hit. At release the whole lane flashes as a low frost line (the
-- launch). Behind the runner, inside the camera cone (28 studs), the ribbon stays a low floor strip (law 8). The shards
-- that stay are the hook's tail field (drawn from its CastVerb).
function Moves.F(st)
	local reduced = st.quality == "Reduced"
	local fp = st.footprint or {}
	local dir = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, st.direction) or st.direction
	local start = floorBelow(typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero))
	local length = fp.length or 95
	local right = rightOf(dir)
	local move = st.movement
	local moveStart = (type(move) == "table" and move.start) or st.releaseAt
	local moveFinish = (type(move) == "table" and move.finish) or (st.releaseAt + 0.2)
	local dashLen = (type(move) == "table" and typeof(move.from) == "Vector3" and typeof(move.to) == "Vector3") and flat(move.to - move.from).Magnitude or 40
	local freezeAt = st.contactAt - 0.15
	local shatterAt = st.contactAt
	local step = if reduced then 8 else 4
	local n = math.max(2, math.floor(length / step))
	local H = 17
	local LOW = 2.6
	local segs = {}
	for i = 1, n do
		local s = (i - 0.5) / n * length
		segs[i] = {
			s = s,
			at = floorBelow(start + dir * s),
			body = newPart(st, BLOCK, NEON, BLUE, Vector3.one, 1, "pane"),
			edge = newPart(st, BLOCK, NEON, CORE, Vector3.one, 1, "pane"),
			haze = if reduced or i % 2 == 0 then nil else newPart(st, BLOCK, PLASTIC, NAVY, Vector3.one, 1, "haze"),
			shards = {},
		}
		for j = 1, (if reduced then 1 else 2) do
			segs[i].shards[j] = newPart(st, BLOCK, ICEMAT, ICE, Vector3.new(1.0, 2.2, 0.7), 1, "shard")
		end
	end
	local fired = {}
	addLayer(st, splashLayer(st, start, dir, if reduced then 10 else 22, 34, st.releaseAt, 0.45))
	-- Hand / body comet head during the wind-up and the sprint.
	local head = newComet(st, 0.95, reduced)
	addLayer(st, function(t)
		local charge = envelope(t, st.windupAt, moveFinish + 0.05, 0.25, 0.05)
		local p = handOrOrigin(st)
		if p then
			head:Set(p + dir * 0.6 + UP * 0.3, (-dir + UP * 0.1).Unit, 3 + 8 * window(t, moveStart, moveFinish), charge, 1)
		end
		if not fired.charge then
			fired.charge = true
			burst(st, "Energy", "ChargeOrb", { at = function()
				local q = handOrOrigin(st)
				return CFrame.new(q or start)
			end, size = 6, loopFor = math.max(0.2, st.releaseAt - st.windupAt), color = ICETINT })
		end
		stamp(st, "cometHead", charge)
		return t < moveFinish + 0.1
	end)
	addLayer(st, function(t)
		if t < st.releaseAt then
			for _, sg in segs do
				sg.body.Transparency, sg.edge.Transparency = 1, 1
				if sg.haze then
					sg.haze.Transparency = 1
				end
				for _, shard in sg.shards do
					shard.Transparency = 1
				end
			end
			return true
		end
		-- Where the runner is along the lane, and how far the tail has whipped on ahead of it.
		local runS = dashLen * easeOut(window(t, moveStart, moveFinish), 1.4)
		local tipS = runS + (length - dashLen) * easeOut(window(t, moveFinish, freezeAt), 1.8)
		local frozen = window(t, freezeAt, shatterAt)
		local shattered = t >= shatterAt
		local sk = window(t, shatterAt, shatterAt + 0.7)
		for i, sg in segs do
			local passed = sg.s <= tipS
			local age = if passed then math.max(0, t - moveStart - (sg.s / math.max(1, length)) * (freezeAt - moveStart)) else 0
			-- Snake across the lane (a frozen S at the freeze) and twist about the lane axis, up to 45 degrees, so the
			-- ribbon shows its face to the follow camera behind the caster (review lesson: no end-on reads).
			local snake = math.sin(sg.s * 0.085 + 0.6) * 6.5 * clamp01(age * 5)
			local wave = snake + (1 - frozen) * math.sin(sg.s * 0.22 - t * 14) * 1.2 * clamp01(age * 4)
			local twist = 45 * math.sin(sg.s * 0.11 + 1.1)
			-- Height: the launch line everywhere; the full ribbon where the tail has passed, except inside the camera cone
			-- behind the runner (28 studs), where it stays a floor strip.
			local behind = runS - sg.s
			local cone = if behind > -2 and behind < 28 then 1 - clamp01((behind - 22) / 6) else 0
			local full = H * (0.6 + 0.4 * math.sin(math.pi * clamp01(sg.s / length * 0.9 + 0.08)))
			local tipFade = if sg.s > tipS - step * 2 then clamp01((tipS - sg.s) / (step * 2)) else 1
			local h = LOW * envelope(t, st.releaseAt, shatterAt, 0.03, 0.05)
			if passed then
				h = math.max(h, (full * (1 - cone) + LOW * cone) * clamp01(age * 6 + 0.25) * tipFade)
			end
			local pos = sg.at + right * wave
			local standing = (not shattered and h > 0.2) or (shattered and passed and sk < 0.42 and h > 0.2)
			if standing then
				local w = step * 1.12
				local thick = 0.9 + 0.5 * frozen
				sg.body.Size = Vector3.new(w, h, thick)
				local slope = math.cos(sg.s * 0.085 + 0.6) * 6.5 * 0.085
				local along = (dir + right * slope).Unit
				sg.body.CFrame = CFrame.lookAlong(pos, along) * CFrame.Angles(0, 0, rad(twist)) * CFrame.new(0, h * 0.5, 0) * CFrame.Angles(0, math.pi / 2, 0)
				sg.body.Material = if frozen > 0.5 then ICEMAT else NEON
				sg.body.Color = BLUE:Lerp(ICE, frozen)
				sg.body.Transparency = if shattered then clamp01(0.05 + sk / 0.42) else 0.05
				sg.edge.Size = Vector3.new(w, math.max(0.3, h * 0.22), thick + 0.3)
				sg.edge.CFrame = sg.body.CFrame * CFrame.new(0, h * 0.39, 0)
				sg.edge.Transparency = if shattered then clamp01(sk / 0.42) else 0
				sg.edge.Color = CORE
				if sg.haze then
					sg.haze.Size = Vector3.new(w * 2, h * 1.08, 0.5)
					sg.haze.CFrame = sg.body.CFrame * CFrame.new(0, 0, 1.1)
					sg.haze.Transparency = 0.5
				end
				for _, shard in sg.shards do
					shard.Transparency = 1
				end
			end
			if shattered and not standing then
				sg.body.Transparency, sg.edge.Transparency = 1, 1
				if sg.haze then
					sg.haze.Transparency = 1
				end
			end
			if shattered and cone > 0.5 then
				for _, shard in sg.shards do
					shard.Transparency = 1
				end
			elseif shattered then
				-- Shards burst out and up from the ribbon, tumble and settle.
				for j, shard in sg.shards do
					local seed = i * 7 + j
					local out = (right * (hash(seed) * 2 - 1) * 10 + dir * (hash(seed * 3) * 2 - 1) * 3)
					local lift = (6 + 9 * hash(seed * 5)) * 4 * sk * (1 - sk)
					local p = sg.at + out * easeOut(sk, 2) + UP * (1 + lift + (full * 0.5) * (1 - easeOut(sk, 3)) * (1 - cone))
					shard.CFrame = CFrame.new(p) * CFrame.Angles(sk * 9 + seed, sk * 6, sk * 4 + seed)
					shard.Transparency = clamp01((sk - 0.75) / 0.25)
				end
			elseif not standing then
				sg.body.Transparency, sg.edge.Transparency = 1, 1
				if sg.haze then
					sg.haze.Transparency = 1
				end
			end
			if shattered and not fired[i] and i % 3 == 1 then
				fired[i] = true
				speciesBurst(st, "FrostFan", { at = CFrame.new(sg.at), direction = right * (if i % 2 == 0 then 1 else -1), size = 24, lifetime = 0.7, color = ICETINT })
			end
		end
		if shattered and not fired.flash then
			fired.flash = true
			cue("Shatter", st, start + dir * length * 0.5)
			burst(st, "Energy", "Starburst", { at = cameraFacing(start + dir * (dashLen + (length - dashLen) * 0.4) + UP * 7), size = 26, lifetime = 0.35, color = ICETINT })
		end
		if not fired.freeze and t >= freezeAt then
			fired.freeze = true
			cue("Freeze", st)
		end
		stamp(st, "ribbon", if t < shatterAt then tipS / length * H else 0)
		stamp(st, "shards", if shattered then 1 - sk else 0)
		return t < shatterAt + 0.75
	end)
	st.perform = function(t, motion)
		local crouch = smooth(window(t, st.windupAt, st.releaseAt)) * (1 - smooth(window(t, st.releaseAt, st.releaseAt + 0.06)))
		local run = envelope(t, st.releaseAt, moveFinish + 0.1, 0.04, 0.1)
		local skid = envelope(t, moveFinish, st.tailUntil, 0.06, 0.4)
		rootAdd(motion, CFrame.new(0, -0.5 * crouch, 0.4 * crouch), 1)
		pose(motion, "spine", rot(-10, 0, 0), crouch)
		pose(motion, "head", rot(-16, 0, 0), crouch)
		pose(motion, "tail", rot(-60, 0, 0), crouch)
		pose(motion, "foreL", rot(-24, 0, 0), crouch)
		pose(motion, "foreR", rot(-24, 0, 0), crouch)
		-- Sprint: stretched flat, forelegs reaching, hind legs driving, tail straight back.
		rootAdd(motion, rot(-6, 0, 0), run)
		pose(motion, "foreL", rot(60, 0, 0), run)
		pose(motion, "foreR", rot(50, 0, 0), run)
		pose(motion, "hindL", rot(-62, 0, 0), run)
		pose(motion, "hindR", rot(-52, 0, 0), run)
		pose(motion, "tail", rot(12, 0, 0), run)
		pose(motion, "earL", rot(-30, 0, 0), run)
		pose(motion, "earR", rot(-30, 0, 0), run)
		-- Skid: braced sideways, head following the tail as it whips on ahead, then the shatter.
		rootAdd(motion, rot(0, 28, 8), skid)
		pose(motion, "foreL", rot(-30, 0, 0), skid)
		pose(motion, "foreR", rot(-30, 0, 0), skid)
		pose(motion, "head", rot(6, -30, 0), skid)
		pose(motion, "tail", rot(-20, -50, 0), skid)
	end
end

-- An ice fan thrown forward from `at`: seven standing spikes in the fan arc leaning out, the middle tallest, white
-- cores, a splash ring, two FrostFan bakes.
local function fanLayer(st, at, dir, halfAngle, reach, height, t0, scale)
	local reduced = st.quality == "Reduced"
	local count = if reduced then 4 else 7
	local spikes = {}
	for i = 1, count do
		local u = if count == 1 then 0 else (i - 1) / (count - 1) * 2 - 1
		local a = u * halfAngle * 0.82
		local d = turn(dir, a)
		local tall = height * (1 - 0.3 * math.abs(u)) * (0.9 + 0.2 * hash(i * 13 + t0))
		local r = reach * (0.32 + 0.12 * (1 - math.abs(u)))
		spikes[i] = {
			dir = d,
			tall = tall,
			at = floorBelow(at + d * r),
			body = mesh(st, "SpikeSingle", { material = NEON, color = if i % 2 == 0 then BLUE_HOT else BLUE, outline = false }),
			core = if reduced then nil else newPart(st, BLOCK, NEON, CORE, Vector3.one, 1, "spike"),
			haze = if reduced or i % 2 == 0 then nil else newPart(st, BLOCK, PLASTIC, NAVY, Vector3.one, 1, "haze"),
		}
	end
	local splash = mesh(st, "ShockDisc", { material = NEON, color = ICE, outline = false })
	local fired = false
	return function(t)
		if t < t0 then
			for _, sp in spikes do
				hide(sp.body)
			end
			hide(splash)
			return true
		end
		if not fired then
			fired = true
			cue("SkipTouch", st, at)
			speciesBurst(st, "FrostFan", { at = CFrame.new(at), direction = dir, size = height * 1.9, lifetime = 0.7, color = ICETINT })
			if not reduced then
				speciesBurst(st, "FrostFan", { at = CFrame.new(at + turn(dir, 40) * reach * 0.3), direction = turn(dir, 40), size = height * 1.4, lifetime = 0.7, color = ICETINT })
				speciesBurst(st, "FrostFan", { at = CFrame.new(at + turn(dir, -40) * reach * 0.3), direction = turn(dir, -40), size = height * 1.4, lifetime = 0.7, color = ICETINT })
			end
		end
		local grow = easeOut(window(t, t0, t0 + 0.12), 2.2)
		local fade = clamp01((t - (t0 + 0.55)) / 0.45)
		for _, sp in spikes do
			local h = sp.tall * grow
			if sp.body then
				local frame = CFrame.lookAlong(sp.at, sp.dir) * CFrame.Angles(rad(-28), 0, 0)
				local wide = 3.4 * scale
				sp.body:SetSize(Vector3.new(wide, math.max(0.3, h), wide * 1.15))
				sp.body:PivotTo(frame)
				sp.body:SetTransparency(fade)
			end
			if sp.core then
				sp.core.Size = Vector3.new(0.9 * scale, math.max(0.2, h * 0.85), 0.9 * scale)
				sp.core.CFrame = CFrame.lookAlong(sp.at, sp.dir) * CFrame.Angles(rad(-28), 0, 0) * CFrame.new(0, h * 0.4, 0)
				sp.core.Transparency = fade
			end
			if sp.haze then
				sp.haze.Size = Vector3.new(5 * scale, math.max(0.2, h * 0.9), 0.4)
				sp.haze.CFrame = CFrame.lookAlong(sp.at, sp.dir) * CFrame.Angles(rad(-28), 0, 0) * CFrame.new(0, h * 0.45, 1.1)
				sp.haze.Transparency = 1 - 0.5 * (1 - fade)
			end
		end
		if splash then
			local r = 2 + 5 * easeOut(window(t, t0, t0 + 0.3), 2)
			splash:SetSize(Vector3.new(2 * r, 0.4, 2 * r))
			splash:PivotTo(CFrame.new(at + UP * 0.1))
			splash:SetTransparency(clamp01(window(t, t0, t0 + 0.8) ^ 1.4))
		end
		stamp(st, "iceFan", height * grow * (1 - fade))
		if fade >= 1 then
			for _, sp in spikes do
				free(st, sp.body)
				if sp.core then
					sp.core.Transparency = 1
				end
				if sp.haze then
					sp.haze.Transparency = 1
				end
			end
			free(st, splash)
			return false
		end
		return true
	end
end

-- R · Perigee skip. One low Leap; the stoat skips three times like a stone (its body bounces and rolls), trailing a
-- comet tail. At each touch (server parts at a third, two thirds and the end) an ice fan 16-20 tall is thrown forward.
function Moves.R(st)
	local reduced = st.quality == "Reduced"
	local dir = st.direction
	local heights = { 17, 18, 21 }
	local scales = { 0.85, 1.0, 1.25 }
	for i, part in st.parts do
		local fp = partFootprint(st, part) or {}
		local at = floorBelow(partCentre(st, part))
		local d = typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, dir) or dir
		local half = (fp.angle or 120) * 0.5
		local reach = fp.radius or 24
		addLayer(st, fanLayer(st, at, d, half, reach, heights[i] or 18, part.at or st.contactAt, scales[i] or 1))
	end
	-- The takeoff: an ice splash bursts forward off the floor at release.
	local root = casterRoot(st)
	addLayer(st, splashLayer(st, floorBelow((root and root.Position) or st.origin or Vector3.zero), dir, if reduced then 14 else 44, 30, st.releaseAt, 0.5))
	-- The comet tail streaming behind the skipping caster.
	local trail = newComet(st, 0.8, reduced)
	local move = st.movement
	local moveStart = (type(move) == "table" and move.start) or st.releaseAt
	local moveFinish = (type(move) == "table" and move.finish) or (st.releaseAt + 0.6)
	addLayer(st, function(t)
		local a = envelope(t, moveStart - 0.05, moveFinish + 0.2, 0.05, 0.2)
		local p = tailTip(st) or handOrOrigin(st)
		if p then
			trail:Set(p, (-dir + UP * 0.12).Unit, 10 * a, a, 1)
		end
		stamp(st, "skipTrail", a)
		return t < moveFinish + 0.25
	end)
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, st.releaseAt)) * (1 - smooth(window(t, st.releaseAt, st.releaseAt + 0.05)))
		local u = window(t, moveStart, moveFinish)
		local skipping = envelope(t, moveStart, moveFinish + 0.15, 0.03, 0.15)
		-- Three low arcs: bounce up between touches, flatten and roll like a stone.
		local bounce = math.abs(math.sin(u * math.pi * 3)) * 2.2 * skipping
		local roll = math.sin(u * math.pi * 6) * 14 * skipping
		rootAdd(motion, CFrame.new(0, bounce - 0.4 * load, 0) * rot(-4 * load, 0, roll), 1)
		pose(motion, "spine", rot(-12, 0, 0), load)
		pose(motion, "head", rot(-10, 0, 0), load)
		pose(motion, "tail", rot(-40, 0, 0), load)
		pose(motion, "spine", rot(0, 0, 0), skipping)
		pose(motion, "foreL", rot(70, 0, 0), skipping)
		pose(motion, "foreR", rot(70, 0, 0), skipping)
		pose(motion, "hindL", rot(-70, 0, 0), skipping)
		pose(motion, "hindR", rot(-70, 0, 0), skipping)
		pose(motion, "tail", rot(10, math.sin(u * math.pi * 6) * 30, 0), skipping)
		pose(motion, "head", rot(8, 0, 0), skipping)
		local land = envelope(t, moveFinish, st.tailUntil, 0.05, 0.4)
		pose(motion, "spine", rot(-8, 0, 0), land)
		pose(motion, "foreL", rot(-20, 0, 0), land)
		pose(motion, "foreR", rot(-20, 0, 0), land)
	end
end

-- ── Q night sky (one per client) ─────────────────────────────────────────────────────────────────
-- The sky goes deep blue and stars come out: a navy sky dome (an inverted sphere round the target, visible from inside),
-- forty twinkling stars on it, and a grade that darkens and blues the scene; near the landing the light turns white.
-- A second Q while the sky is up extends it instead of stacking.
local nightSky = nil

local function attachNightGrade(sk)
	if sk.grade then
		return
	end
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "S48NightGrade"
	grade.Parent = Lighting
	sk.grade = grade
end

local function acquireSky(st, center)
	local ownerManual = st.kind == "avatar" and player ~= nil and st.userId == player.UserId
	if nightSky and not nightSky.done then
		if st.tailUntil > nightSky.untilAt then
			nightSky.untilAt = st.tailUntil
		end
		nightSky.whiteAt = math.max(nightSky.whiteAt, st.contactAt)
		if ownerManual then
			attachNightGrade(nightSky)
		end
		nightSky.reused = (nightSky.reused or 0) + 1
		return nightSky
	end
	local reduced = st.quality == "Reduced"
	local sk = { center = center, startAt = st.windupAt, untilAt = st.tailUntil, whiteAt = st.contactAt, own = {}, meshes = {}, floorY = center.Y, stars = {}, reduced = reduced }
	sk.poolId = tostring(st.castId) .. "#sky"
	sk.quality = st.quality
	-- The sky: the kit's SphereShell (thin-walled, visible from inside), 440 across, round the camera, navy neon.
	sk.dome = mesh(sk, "SphereShell", { material = NEON, color = NAVY, outline = false, size = Vector3.one * 440, lifetime = 30 })
	for i = 1, (if reduced then 18 else 40) do
		local az = hash(i * 1.7) * TAU
		local el = rad(14 + 62 * hash(i * 2.3))
		local d = Vector3.new(math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el))
		local star = newPart(sk, BALL, NEON, if i % 5 == 0 then EMBER elseif i % 3 == 0 then ICE else CORE, Vector3.one * (1.6 + 2.2 * hash(i * 5.1)), 1, "orb")
		sk.stars[i] = { part = star, dir = d, phase = hash(i * 9.3) * TAU, size = star.Size.X }
	end
	if ownerManual then
		attachNightGrade(sk)
	end
	nightSky = sk
	return sk
end

local function endSky(sk)
	if sk.done then
		return
	end
	sk.done = true
	destroyOwn(sk)
	for h in sk.meshes do
		pcall(function()
			h:Release()
		end)
	end
	if Pool then
		pcall(Pool.ReleaseCast, sk.poolId)
	end
	if sk.grade then
		sk.grade:Destroy()
	end
	if nightSky == sk then
		nightSky = nil
	end
end

local function stepSky(now)
	local sk = nightSky
	if not sk then
		return
	end
	if now > sk.untilAt + 0.05 then
		endSky(sk)
		return
	end
	local dark = smooth(window(now, sk.startAt, sk.startAt + 0.6)) * (1 - smooth(window(now, sk.untilAt - 0.9, sk.untilAt)))
	local white = envelope(now, sk.whiteAt - 0.45, sk.whiteAt + 0.15, 0.4, 0.15)
	sk.dark, sk.white = dark, white
	local camera = Workspace.CurrentCamera
	local camPos = if camera then camera.CFrame.Position else sk.center
	local domeCentre = Vector3.new(camPos.X, sk.center.Y, camPos.Z)
	if sk.dome then
		sk.dome:PivotTo(CFrame.new(domeCentre))
		sk.dome:SetTransparency(1 - dark * (0.92 - 0.2 * white))
		sk.dome:SetColor(NAVY:Lerp(NAVY_MID, white))
	end
	for i, s in sk.stars do
		local tw = 0.6 + 0.4 * math.sin(now * 3 + s.phase)
		s.part.CFrame = CFrame.new(domeCentre + s.dir * 200)
		s.part.Size = Vector3.one * s.size * (0.8 + 0.4 * tw)
		s.part.Transparency = 1 - clamp01(dark * 1.4 - 0.3) * (1 - 0.6 * white) * tw
	end
	-- Grade: darker and bluer as the sky turns; white near the landing (eased, never a flash).
	if sk.grade then
		sk.grade.Brightness = -0.18 * dark + 0.14 * white
		sk.grade.Contrast = 0.12 * dark
		sk.grade.Saturation = -0.15 * dark
		sk.grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(150, 168, 255), dark * (1 - white))
	end
end

-- Q · Falling trail. The sky turns, a comet appears small and far with a tail across half the sky, grows for 1.5 s as
-- the tail sweeps overhead, and lands on the target: an ice core 25 across, an impact column 70 tall, a ring of frozen
-- spray to the D-XL edge. A beat later the tail arrives as a second wall of ice needles round the ring.
function Moves.Q(st)
	local reduced = st.quality == "Reduced"
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local center = floorBelow((parts[1] and parts[1].origin) or st.aim or st.origin or Vector3.zero)
	local dir = st.direction
	local right = rightOf(dir)
	local impactAt = (st.parts[1] and st.parts[1].at) or st.contactAt
	local wallAt = (st.parts[2] and st.parts[2].at) or (impactAt + 0.45)
	local appearAt = st.windupAt + 0.2
	acquireSky(st, center)
	-- 1. The comet across the sky: far and small, then growing along a descending path that passes over the camera.
	-- Far and low enough to sit inside the follow camera's frame (about 7 degrees above the horizon, gate run 2: at
	-- 150 up it never entered the frame until the fall).
	local skyFar = center + dir * 280 + right * 70 + UP * 48
	local bigHead = newPart(st, BALL, NEON, CORE, Vector3.one, 1, "orb")
	local bigHalo = newPart(st, BALL, NEON, ICE, Vector3.one, 1, "orb")
	local skyTail = {}
	for i = 1, (if reduced then 3 else 6) do
		skyTail[i] = {
			body = newPart(st, CYL, NEON, if i <= 2 then CORE elseif i <= 4 then ICE else BLUE, Vector3.one, 1, "beam"),
			haze = if reduced then nil else newPart(st, CYL, PLASTIC, NAVY_MID, Vector3.one, 1, "haze"),
		}
	end
	addLayer(st, function(t)
		local k = window(t, appearAt, impactAt)
		local fallEnd = wallAt + 0.25
		if t < appearAt or t > fallEnd then
			bigHead.Transparency, bigHalo.Transparency = 1, 1
			for _, s in skyTail do
				s.body.Transparency = 1
				if s.haze then
					s.haze.Transparency = 1
				end
			end
			return t <= fallEnd
		end
		if t >= impactAt then
			-- The falling trail: the head is in the floor; the tail, still in the sky, falls after it onto the ring and
			-- arrives as the needle wall (part 2). It hangs above the column at the held peak, comet white over navy.
			bigHead.Transparency, bigHalo.Transparency = 1, 1
			local f = window(t, impactAt, wallAt)
			-- Beside the column (to its right in the follow view), so the held peak shows column and trail together.
			local root = center + right * (20 * (1 - f)) + UP * (18 * (1 - easeIn(f, 1.6)) + 3)
			-- Mostly away from the camera and up: it climbs from beside the column back toward the far sky it fell from,
			-- so it projects as one long diagonal streak inside the frame (gate7: sideways and up it left the frame).
			local back = (right * 0.45 + UP * 0.3 - (center - skyFar).Unit * 0.85).Unit
			local len = 120 * (1 - 0.85 * easeIn(f, 1.3))
			local prev = root
			for i, s in ipairs(skyTail) do
				local u = i / #skyTail
				local p = root + back * len * u + right * (14 * u * u * (1 - f))
				local r = 9 * (1 - 0.75 * u) * (1 - 0.6 * f) + 0.6
				segment(s.body, prev, p, r)
				s.body.Transparency = clamp01(0.05 + 0.55 * u + window(t, wallAt, fallEnd))
				if s.haze then
					segment(s.haze, prev, p, r * 1.9)
					s.haze.Transparency = clamp01(0.5 + 0.35 * u + window(t, wallAt, fallEnd))
				end
				prev = p
			end
			stamp(st, "fallingTrail", len * (1 - f))
			return true
		end
		-- Slow in, then a final fall in the last quarter.
		local approach = 0.55 * easeIn(window(k, 0, 0.75), 1.4) + 0.45 * easeIn(window(k, 0.75, 1), 1.8)
		local head = skyFar:Lerp(center + UP * 1.5, approach)
		local toward = (center - skyFar).Unit
		-- The tail lies across the sky (sideways and up, so it spans half the frame), and sweeps overhead toward the
		-- camera as the head comes in.
		local back = (right * (0.85 - 0.5 * k) + UP * (0.3 + 0.2 * k) - toward * (0.25 + 0.6 * k)).Unit
		local size = 3 + 22 * easeIn(k, 2.2)
		bigHead.Size = Vector3.one * size
		bigHead.CFrame = CFrame.new(head)
		bigHead.Transparency = 0
		bigHalo.Size = Vector3.one * size * 1.7
		bigHalo.CFrame = CFrame.new(head)
		bigHalo.Transparency = 0.55
		-- The tail: half the sky long, sweeping as the head comes in (it bends toward the far sky).
		local len = 180 * (0.6 + 0.4 * k)
		local bend = right * (40 * (1 - k)) + UP * (20 * (1 - k))
		local prev = head
		for i, s in ipairs(skyTail) do
			local u = i / #skyTail
			local p = head + back * len * u + bend * (u * u)
			local r = size * 0.42 * (1 - 0.8 * u) + 0.6
			segment(s.body, prev, p, r)
			s.body.Transparency = 0.1 + 0.6 * u
			if s.haze then
				segment(s.haze, prev, p, r * 1.9)
				s.haze.Transparency = 0.55 + 0.35 * u
			end
			prev = p
		end
		stamp(st, "skyComet", size)
		return true
	end)
	-- 2. The impact: core, column, spray ring.
	local core = mesh(st, "ShardCluster", { material = NEON, color = ICE, outline = false })
	local coreIce = newPart(st, BALL, ICEMAT, ICE, Vector3.one, 1, "boulder")
	local column = mesh(st, "PillarColumn", { material = NEON, color = CORE, outline = false })
	local columnOuter = mesh(st, "PillarColumn", { material = NEON, color = ICE, outline = false })
	local columnHaze = newPart(st, CYL, PLASTIC, NAVY, Vector3.one, 1, "haze")
	local sprayWall = mesh(st, "RingWall", { material = NEON, color = ICE, outline = false })
	local sprayDisc = mesh(st, "ShockDisc", { material = NEON, color = CORE, outline = false })
	local fired = {}
	addLayer(st, function(t)
		if t < impactAt then
			hide(core)
			hide(column)
			hide(columnOuter)
			hide(sprayWall)
			hide(sprayDisc)
			coreIce.Transparency, columnHaze.Transparency = 1, 1
			return true
		end
		if not fired.impact then
			fired.impact = true
			cue("CometImpact", st, center)
			speciesBurst(st, "ImpactColumn", { at = CFrame.new(center), size = 96, lifetime = 1.6, color = ICETINT })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center), size = 80, lifetime = 0.9, color = ICETINT })
			if not reduced then
				burst(st, "Impact", "CraterRim", { at = CFrame.new(center), size = 34, lifetime = 1.4, color = ICETINT })
			end
		end
		local up = easeOut(window(t, impactAt, impactAt + 0.16), 2.2)
		local colFade = clamp01((t - (impactAt + 1.1)) / 0.7)
		local H = 70 * up
		if column then
			column:SetSize(Vector3.new(18, math.max(0.5, H), 18))
			column:PivotTo(CFrame.new(center) * CFrame.Angles(0, t * 4, 0))
			column:SetTransparency(colFade)
		end
		if columnOuter then
			columnOuter:SetSize(Vector3.new(34, math.max(0.5, H * 0.97), 34))
			columnOuter:PivotTo(CFrame.new(center) * CFrame.Angles(0, -t * 3, 0))
			columnOuter:SetTransparency(clamp01(0.25 + colFade))
		end
		segment(columnHaze, center + UP * 0.5, center + UP * math.max(1, H * 0.92), 25)
		columnHaze.Transparency = 1 - 0.5 * (1 - colFade) * up
		-- The ice core, 25 across, half buried.
		local cg = easeOut(window(t, impactAt, impactAt + 0.12), 2)
		local coreFade = clamp01((t - (st.tailUntil - 0.6)) / 0.6)
		if core then
			core:SetSize(Vector3.new(1, 0.53013, 0.87467) * 25 * cg)
			core:PivotTo(CFrame.new(center + UP * 3) * CFrame.Angles(0, 0.4, 0))
			core:SetTransparency(coreFade)
		end
		coreIce.Size = Vector3.new(16, 9, 16) * cg
		coreIce.CFrame = CFrame.new(center + UP * 1)
		coreIce.Transparency = if cg > 0.05 then clamp01(0.05 + coreFade) else 1
		-- The spray ring racing to the field's edge (D-XL, radius 40): a frozen spray wall and a white disc front.
		local rk = window(t, impactAt, impactAt + 0.55)
		local r = 6 + 32 * easeOut(rk, 2)
		local sprayFade = clamp01((t - (impactAt + 0.9)) / 0.8)
		if sprayWall then
			sprayWall:SetSize(Vector3.new(2 * r, 11 * (1 - 0.35 * rk) + 1, 2 * r))
			sprayWall:PivotTo(CFrame.new(center))
			sprayWall:SetTransparency(clamp01(0.1 + sprayFade))
		end
		if sprayDisc then
			sprayDisc:SetSize(Vector3.new(2 * r, 0.5, 2 * r))
			sprayDisc:PivotTo(CFrame.new(center + UP * 0.1))
			sprayDisc:SetTransparency(clamp01(0.2 + rk * 0.5 + sprayFade))
		end
		stamp(st, "impactColumn", H * (1 - colFade))
		stamp(st, "iceCore", 25 * cg * (1 - coreFade))
		stamp(st, "sprayRing", r * (1 - sprayFade))
		if t > st.tailUntil then
			return false
		end
		return true
	end)
	-- 3. The needle wall: the tail arrives round the ring a beat later.
	local needles = {}
	local count = if reduced then 10 else 22
	for i = 1, count do
		local a = (i - 1) / count * TAU + hash(i) * 0.1
		local r = 26 + 10 * hash(i * 3.3)
		local p = floorBelow(center + (dir * math.cos(a) + right * math.sin(a)) * r)
		needles[i] = {
			at = p,
			out = (dir * math.cos(a) + right * math.sin(a)),
			tall = 20 + 9 * hash(i * 5.7),
			delay = (i - 1) / count * 0.18,
			body = mesh(st, "SpikeSingle", { material = NEON, color = if i % 3 == 0 then CORE else ICE, outline = false }),
		}
	end
	addLayer(st, function(t)
		if t < wallAt then
			for _, nd in needles do
				hide(nd.body)
			end
			return true
		end
		if not fired.wall then
			fired.wall = true
			cue("NeedleWall", st, center)
			for i = 1, (if reduced then 3 else 6) do
				local a = (i - 1) / (if reduced then 3 else 6) * TAU
				speciesBurst(st, "NeedleWall", { at = CFrame.new(floorBelow(center + (dir * math.cos(a) + right * math.sin(a)) * 31)), size = 40, lifetime = 1.1, color = ICETINT })
			end
		end
		local alive = false
		for _, nd in needles do
			local g = easeOut(window(t, wallAt + nd.delay, wallAt + nd.delay + 0.1), 2)
			local fade = clamp01((t - (wallAt + 1.1)) / 0.5)
			local h = nd.tall * g
			if nd.body then
				nd.body:SetSize(Vector3.new(3.2, math.max(0.3, h), 3.6))
				nd.body:PivotTo(CFrame.lookAlong(nd.at, nd.out) * CFrame.Angles(rad(-20), 0, 0))
				nd.body:SetTransparency(fade)
			end
			alive = alive or fade < 1
		end
		stamp(st, "needleWall", alive and 1 or 0)
		return alive
	end)
	-- 4. Performance: sits up and watches the comet come in, braces as it lands, tail flared.
	st.perform = function(t, motion)
		local watch = smooth(window(t, st.windupAt, st.windupAt + 0.4)) * (1 - smooth(window(t, impactAt - 0.25, impactAt)))
		local brace = envelope(t, impactAt - 0.25, st.tailUntil, 0.15, 0.6)
		local track = window(t, appearAt, impactAt)
		motion.rootPivot = Vector3.new(0, 0, 2)
		rootAdd(motion, CFrame.new(0, 0.7 * watch, 0) * rot(34 * watch, 0, 0), 1)
		pose(motion, "head", rot(26 - 30 * track, 10 * (1 - track), 0), watch)
		pose(motion, "foreL", rot(60, 0, -8), watch)
		pose(motion, "foreR", rot(60, 0, 8), watch)
		pose(motion, "tail", rot(-30, 0, 0), watch)
		pose(motion, "earL", rot(-10, 0, 18), watch)
		pose(motion, "earR", rot(-10, 0, -18), watch)
		rootAdd(motion, CFrame.new(0, -0.5 * brace, 0.6 * brace), 1)
		pose(motion, "spine", rot(-10, 0, 0), brace)
		pose(motion, "head", rot(-16, 0, 0), brace)
		pose(motion, "tail", rot(-60, 0, 0), brace)
		pose(motion, "foreL", rot(-18, 0, -10), brace)
		pose(motion, "foreR", rot(-18, 0, 10), brace)
	end
end

-- ── The hook's tails: lingering Slow fields (CastVerb "Slow" with field.slowField) ───────────────────────────
-- Each tail lives exactly until field.expiresAt on the server clock and outlives its cast. A lane tail is a 12-wide
-- strip of fallen ice shards over a frost line; a ring tail is frozen needle stubs round the annulus. Both glint in
-- the palette and fade through the law 11 pass.
local function spawnTail(payload)
	local field = payload.field
	local fpd = field.footprint
	if type(fpd) ~= "table" or typeof(fpd.origin) ~= "Vector3" or tails[field.id] then
		return
	end
	local expiresAt = tonumber(field.expiresAt) or (serverNow() + (tonumber(field.duration) or 4))
	local at = tonumber(payload.at) or serverNow()
	local reduced = player and player:GetAttribute("ReducedEffects") == true
	local tail = { id = field.id, own = {}, meshes = {}, bornAt = at, expiresAt = expiresAt, floorY = floorBelow(fpd.origin).Y, pieces = {} }
	local function piece(p, baseAlpha, kind)
		table.insert(tail.pieces, { part = p, base = baseAlpha, kind = kind })
	end
	if fpd.kind == "lane" or fpd.kind == "path" then
		local dir = unitFlat(fpd.direction or -Vector3.zAxis)
		local right = rightOf(dir)
		local length = fpd.length or 60
		local width = fpd.width or 12
		local mid = floorBelow(fpd.origin + dir * length * 0.5)
		for _, off in { -0.32, 0, 0.32 } do
			local line = newPart(tail, BLOCK, NEON, if off == 0 then ICE else BLUE, Vector3.new(if off == 0 then 1.6 else 0.8, 0.16, length * 0.96), 1)
			line.CFrame = CFrame.lookAlong(mid + right * off * width + UP * 0.08, dir)
			piece(line, if off == 0 then 0.25 else 0.45, "line")
		end
		local n = math.floor(length / (if reduced then 7 else 3.5))
		for i = 1, n do
			local s = (i - 0.5) / n * length
			local p = floorBelow(fpd.origin + dir * s + right * (hash(i * 3.1) * 2 - 1) * width * 0.38)
			local h = 1.4 + 2.2 * hash(i * 7.7)
			local shard = newPart(tail, BLOCK, ICEMAT, ICE, Vector3.new(0.9, h, 0.7), 1, "shard")
			shard.CFrame = CFrame.new(p + UP * (h * 0.35)) * rot(hash(i) * 50 - 25, hash(i * 2) * 360, hash(i * 5) * 50 - 25)
			piece(shard, 0.05, "shard")
		end
	else
		local centre = floorBelow(fpd.origin)
		local inner = fpd.inner or 0
		local outer = fpd.outer or fpd.radius or 20
		local n = if reduced then 14 else 30
		for i = 1, n do
			local a = (i - 0.5) / n * TAU + hash(i) * 0.2
			local r = inner + (outer - inner) * (0.2 + 0.7 * hash(i * 4.4))
			local p = floorBelow(centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r)
			local h = 1.6 + 2.6 * hash(i * 6.1)
			local stub = newPart(tail, BLOCK, ICEMAT, ICE, Vector3.new(1, h, 0.8), 1, "boulder")
			stub.CFrame = CFrame.new(p + UP * (h * 0.35)) * rot(hash(i) * 40 - 20, math.deg(a), 0)
			piece(stub, 0.05, "shard")
		end
		local ring = newPart(tail, CYL, NEON, ICE, Vector3.new(0.14, (inner + outer), (inner + outer)), 1)
		ring.CFrame = CFrame.new(centre + UP * 0.07) * CFrame.Angles(0, 0, math.pi / 2)
		piece(ring, 0.8, "line")
	end
	tails[field.id] = tail
	stats.tails += 1
	stats.lastTail = { id = field.id, kind = fpd.kind, life = expiresAt - at }
end

local function stepTails(now)
	for id, tail in tails do
		if now >= tail.expiresAt then
			destroyOwn(tail)
			tails[id] = nil
		else
			local inK = window(now, tail.bornAt, tail.bornAt + 0.15)
			local outK = window(now, tail.expiresAt - 0.4, tail.expiresAt)
			local a = inK * (1 - outK)
			for _, pc in tail.pieces do
				local glint = if pc.kind == "line" then 0.15 * math.sin(now * 6 + pc.part.Position.X * 0.3) else 0
				pc.part.Transparency = 1 - (1 - clamp01(pc.base + glint)) * a
			end
			law11Pass(tail)
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
-- Skinned companion pose (near5-1210): with AbilityOverhaul on, CastDirector poses only the avatar for a migrated
-- kit, and the Articulation performance in this module needs the legacy block rig, so a pet cast asks PetController
-- for this species' BodyPlanProfiles casts[action] pose on the server cast clock (the legacy path's pose).
local petPoser
local function posePetCaster(payload, st)
	if petPoser == nil then
		petPoser = optional(controllers, "PetController") or false -- required lazily: no load-order cycle
	end
	if petPoser and petPoser.Pose then
		pcall(petPoser.Pose, st.userId, payload.action, st.windupAt, st.releaseAt, "Pet", payload.aim, payload.solo,
			payload.targetId, st.slot, st.species or KIT_ID)
	end
end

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
	if st.kind == "pet" then
		posePetCaster(payload, st)
	end
	local script = Moves[st.slot]
	if script then
		local ok, err = pcall(script, st)
		if not ok then
			noteError(err)
			warn("[S48] " .. tostring(err))
		end
	end
end

local ownCasts = {} -- castIds this module accepted (so a field event names an S48 cast even after it ended)
local function onEvent(kind, payload)
	if type(payload) ~= "table" then
		return
	end
	if kind == "CastAccepted" then
		onAccepted(payload)
		if casts[payload.castId] then
			ownCasts[payload.castId] = os.clock()
		end
		return
	end
	if kind == "CastVerb" then
		if payload.verb == "Slow" and type(payload.field) == "table" and payload.field.slowField and ownCasts[payload.castId] then
			local ok, err = pcall(spawnTail, payload)
			if not ok then
				noteError(err)
			end
		end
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
local recent = {}
S48.Recent = recent
-- Re-pose cost per pet body per frame (S13's convention, read by tools/ability_gate).
S48.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }

local function step()
	if not enabled() then
		if next(casts) then
			for _, st in casts do
				finishState(st)
			end
		end
		for id, tail in tails do
			destroyOwn(tail)
			tails[id] = nil
		end
		if nightSky then
			endSky(nightSky)
		end
		return
	end
	stats.frames += 1
	local now = serverNow()
	-- Performances first, so the sockets the layers read are this frame's pose.
	local petMotions = {}
	for _, st in casts do
		st.t = clockOf(st.castId)
		if st.perform and st.kind == "pet" then
			local model = st.model
			if not model or not model.Parent then
				model = companionModel(st.userId)
				st.model = model
			end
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
	for model, motion in petMotions do
		local p0 = os.clock()
		local ok, err = pcall(applyPose, model, motion)
		local us = (os.clock() - p0) * 1e6
		S48.Stats.poseMicros += us
		S48.Stats.poseFrames += 1
		S48.Stats.poseMaxMicros = math.max(S48.Stats.poseMaxMicros, us)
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
		law11Pass(st)
		softFlush(st, st.t)
		if (not alive and st.t > st.releaseAt) or st.t > st.tailUntil + 0.5 then
			recent[id] = st
			task.delay(8, function()
				recent[id] = nil
			end)
			finishState(st)
		end
	end
	local ok, err = pcall(stepSky, now)
	if not ok then
		noteError(err)
	end
	if nightSky and not nightSky.done then
		law11Pass(nightSky)
		softFlush(nightSky, now)
	end
	ok, err = pcall(stepTails, now)
	if not ok then
		noteError(err)
	end
	for id, at in ownCasts do
		if os.clock() - at > 60 then
			ownCasts[id] = nil
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function S48.Start()
	if started then
		return
	end
	started = true
	S48.connections = {}
	RunService:BindToRenderStep("S48SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
		local t0 = os.clock()
		local ok, err = pcall(step)
		if next(casts) then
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
		if not remote or S48.stopped then
			return
		end
		S48.connections[#S48.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				noteError(err)
			end
		end)
	end)
	-- Preload the sheets this kit plays once at start (since v236 the player warms sheets requested while the switch is
	-- off when it turns on; no species re-warm).
	if Flip and Flip.Preload then
		local list = { { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "ChargeOrb" }, { "Impact", "ShockRingGround" },
			{ "Impact", "CraterRim" }, { "Impact", "ImpactFlash" }, { "Impact", "RubbleSpray" }, { "Impact", "DustColumn" } }
		if Species then
			for _, effect in { "CometBurst", "FrostFan", "ImpactColumn", "NeedleWall" } do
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

function S48.Debug()
	local live = {}
	for id, st in casts do
		local ownN = #st.own
		local meshN = 0
		for _ in st.meshes do
			meshN += 1
		end
		table.insert(live, { castId = id, slot = st.slot, beat = st.beat, kind = st.kind, layers = #st.layers, quality = st.quality,
			flips = #st.flips, own = ownN, meshes = meshN, t = st.t and (st.t - st.windupAt) })
	end
	local tailN = 0
	for _ in tails do
		tailN += 1
	end
	return { stats = stats, live = live, tails = tailN, sky = nightSky ~= nil, species = Species ~= nil }
end

-- Studio capture helper: wait for the next S48 cast of `slot` (optionally `kind`), then freeze the Cast Director clock
-- at st[field] + offset. Returns the cast's clocks.
function S48.WaitFreeze(slot, field, offset, kind, timeout)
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
		S48.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function S48.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	S48.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		S48.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function S48.Thaw()
	S48.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy and require a fresh clone whose Source the command bar has set.
function S48.Stop()
	S48.stopped = true
	RunService:UnbindFromRenderStep("S48SpeciesLayers")
	for _, c in S48.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for id, tail in tails do
		destroyOwn(tail)
		tails[id] = nil
	end
	if nightSky then
		endSky(nightSky)
	end
end

function S48.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	S48.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("S48StudioBridge")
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

function S48.LayerLog(castId)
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
function S48.ProbeBurst(library, effect, opts)
	if not IS_STUDIO or not Flip then
		return nil
	end
	opts = opts or {}
	if typeof(opts.at) == "Vector3" then
		opts.at = CFrame.new(opts.at)
	end
	opts.castId = opts.castId or "s48probe"
	opts.quality = opts.quality or "Full"
	opts.speciesId = KIT_ID
	opts.color = opts.color or ICETINT
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return { ok = ok, err = (not ok) and tostring(h) or nil, emitters = ok and h and #h.emitters or nil, dropped = ok and h and h.dropped or nil }
end

-- Studio: draw a tail field locally (no server), for a still of the tail.
function S48.ProbeTail(footprint, life)
	if not IS_STUDIO then
		return nil
	end
	local id = "probe" .. tostring(os.clock())
	spawnTail({ at = serverNow(), field = { id = id, slowField = true, footprint = footprint, expiresAt = serverNow() + (life or 4) } })
	return { id = id }
end

-- Studio bench: re-pose cost of n S48 atlas bodies with a full cast pose.
function S48.Bench(n, frames)
	if not IS_STUDIO then
		return nil
	end
	local Rig = require(ReplicatedStorage.Shared.Pets.AtlasPetRig)
	local models = {}
	for i = 1, n or 5 do
		local m = Rig.Build(KIT_ID)
		m:PivotTo(CFrame.new(40 + i * 12, 0, 300))
		m.Parent = propParent()
		models[i] = m
	end
	local total, peak = 0, 0
	for _ = 1, frames or 120 do
		local t0 = os.clock()
		for _, m in models do
			local motion = { rootPivot = Vector3.new(0, 0, 2), root = CFrame.new(0, 0.6, 0) * rot(30, 0, 0) }
			pose(motion, "head", rot(20, 10, 0), 1)
			pose(motion, "spine", rot(-6, 12, 0), 1)
			for _, sd in { "L", "R" } do
				pose(motion, "fore" .. sd, rot(60, 0, 0), 1)
				pose(motion, "hind" .. sd, rot(-30, 0, 0), 1)
			end
			pose(motion, "tail", rot(-40, 30, 0), 1)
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

S48.Moves = Moves
S48.Channels = CHANNELS

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("S48StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "S48StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = S48[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

S48.Start()

return S48
