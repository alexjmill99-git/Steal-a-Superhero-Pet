--!nonstrict
-- L03 Stillwind species layers for the pet ability overhaul (Phase 4 batch 3, claude-ability-l03-1201).
--
-- Kit: Shared.Pets.AbilityKits.L03 (roster-2 "L03 Stillwind": stasis, Tier 5, Heavy). This module draws what is
-- specific to the species on top of the Cast Director's shared spectacle stack: the still-air sheets of the M1 glides
-- and the frost they leave hanging, the faceted snow dome of the squall that stops dead and drops as ice, the wide pale
-- band of Thermal theft with the curtains of heat shimmer it draws off the lane, the ring of still-air panes that comes
-- down under the hovering harrier, the frost steps and stop shells on enemies (the hook), and the Dead calm set piece
-- (the world-space fade over the field, hanging debris, the slate sky bank, the harrier's three passes drawing thin
-- cyan lines, and the three ice walls 50 tall). Hero meshes come from VfxMeshPool, cast geometry (panes, facets, slabs,
-- lines, debris, shells) is built here from pooled own parts, the Niagara layers play through AbilityFlipbookPlayer
-- (shared Energy/Impact bakes plus the species bakes in Shared.Vfx.L03StillwindNiagara, registered as
-- AbilityLibrary.Stillwind), and the pet performance re-poses the AtlasPetRig harrier.
-- The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L03 only draws hand-side frost there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L03". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies.
--
-- Hook (server op `stage` key "Still", plus markBonus x3): Mark CastVerb targets with phase = "stage" and key = "Still"
-- carry each enemy's stillness steps (step 1: frost at the feet; step 2: frost to the waist; 3 = stopped: a glacier ice
-- shell); a hit result with weakPoint = true is the triple landing on a stopped enemy, drawn as the shell shattering.
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the hand / CastOrigin layers follow the caster socket every frame; released sheets, the dome,
-- the band, the panes, the lines and the walls leave it at release and stand at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- M1, E and F pose the harrier on its own casts. R and Q are harrier set pieces: on the avatar's cast too, the owner's
-- equipped Stillwind flies them (hover at 30, the three passes); without a companion a frost stand-in flies instead.
-- Studio entry: L03.Debug(), L03.WaitFreeze(...), L03.FreezeAt(...), L03.Thaw(), L03.LayerLog(), L03.Bench(n, frames),
-- L03.Stats (poseMicros / poseFrames / poseMaxMicros, S13's convention for the gate's re-pose cost).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L03 = {}

local KIT_ID = "L03"
local LIB = "Stillwind" -- species Niagara library (L03StillwindNiagara, registered at module start)
local HOOK_KEY = "Still"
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
local SoftPane = optional(controllers, "AbilitySoftPane") -- shared pane helper (soft-hero retrofit): a GlassPane kit mesh with light-ribbon rims
local Ground = optional(controllers, "GroundReaction")
local MeshKitModule = ReplicatedStorage:FindFirstChild("Shared") and ReplicatedStorage.Shared:FindFirstChild("Vfx")
	and ReplicatedStorage.Shared.Vfx:FindFirstChild("MeshKit")
local MeshKit = nil
if MeshKitModule then
	local ok, mk = pcall(require, MeshKitModule)
	MeshKit = if ok then mk else nil
end
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L03StillwindNiagara), registered as AbilityLibrary.Stillwind
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L03StillwindNiagara")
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
local CORE = Color3.fromRGB(244, 250, 255) -- kit core: white
local CYAN = Color3.fromRGB(118, 224, 244) -- kit saturated: frozen cyan (thin lines, seams)
local CYAN_HOT = Color3.fromRGB(196, 246, 253) -- cyan near white (line cores)
local STEEL = Color3.fromRGB(132, 154, 178) -- kit complement: glacier steel blue-grey (walls, fade, ice)
local STEEL_DEEP = Color3.fromRGB(98, 120, 146) -- shaded glacier steel (ice faces in shadow)
local ICE_LIGHT = Color3.fromRGB(172, 192, 212) -- lit glacier steel (ice faces toward the light)
local WALL_A = Color3.fromRGB(84, 106, 132) -- Q wall faces: glacier blue-grey deep enough to stand off a pale sky
local WALL_B = Color3.fromRGB(106, 128, 154)
local PALE = Color3.fromRGB(206, 214, 222) -- kit accent (third hue): pale grey (snow facets, still air)
local SNOW = Color3.fromRGB(234, 240, 246) -- packed snow
local SLATE = Color3.fromRGB(38, 50, 66) -- kit dark: storm slate (alpha haze, wall cores, shells' shadow)
local SLATE_LIFT = Color3.fromRGB(64, 80, 102) -- slate lifted a touch so dark faces read
local TINT = { emissive = CYAN, core = CORE, dark = SLATE }
local TINT_STEEL = { emissive = STEEL, core = CORE, dark = SLATE }
local TINT_PALE = { emissive = PALE, core = CORE, dark = SLATE }

local casts = {} -- castId -> state
local calm = nil -- Dead calm's field (one per client): { st, center, untilAt, done }
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, steps = 0, stops = 0, shatters = 0, idleTrails = 0 }
L03.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false

-- ── Audio envelope hooks (no sounds yet; L03/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L03.SetAudioHook(fn)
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

-- envelope0(t, a, b): 0 -> 1 -> 0 over [a, b] with a sharp rise and a long fall.
local function envelope0(t, a, b)
	if t < a or t > b then
		return 0
	end
	local k = (t - a) / math.max(1e-3, b - a)
	return if k < 0.15 then k / 0.15 else 1 - (k - 0.15) / 0.85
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
	if h and opts.loopFor and st.flips then
		table.insert(st.flips, h)
	end
	return h
end

-- A species bake when the species library is registered, else the named shared stand-in (the take is still open).
local FALLBACK = {
	StillFrost = { "Energy", "EnergyMotes" },
	IceDrop = { "Impact", "RubbleSpray" },
	SquallSnow = { "Energy", "EnergyMotes" },
	HeatShimmer = { "Energy", "SparkShower" },
	CyanTrace = { "Energy", "SparkShower" },
	-- StillAir has no stand-in: the Q dark comes from parts (slate debris, fracture bands) until t01 lands (lead 1 Dec).
}
local function sburst(st, effect, opts)
	if Species and Species[effect] then
		return burst(st, LIB, effect, opts)
	end
	local fb = FALLBACK[effect]
	if fb then
		return burst(st, fb[1], fb[2], opts)
	end
	return nil
end

local function stopFlip(h)
	if h and Flip then
		pcall(Flip.Stop, h)
	end
end

-- ── Own cast geometry (panes, facets, slabs, lines, debris, shells): pooled plain parts ───────────────────────
local fxFolder
local function getFolder()
	if fxFolder and fxFolder.Parent then
		return fxFolder
	end
	fxFolder = Workspace:FindFirstChild("L03Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L03Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

local ownFree = { Block = {}, Cylinder = {}, Ball = {} }
local OWN_CAP = { Full = 110, Reduced = 48 }

local function newOwn(shape)
	local list = ownFree[shape]
	local p = list and table.remove(list)
	if p and p.Parent then
		return p
	end
	p = Instance.new("Part")
	p.Shape = Enum.PartType[shape]
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	p:SetAttribute("L03Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local Stand = {} -- kit stand-ins (soft-hero retrofit G05), defined below own()

local function releaseOwn(p)
	if not p then
		return
	end
	if getmetatable(p) == Stand then
		p:Destroy()
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L03Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- ── Kit stand-ins (soft-hero retrofit G05, 9 Dec) ────────────────────────────────────────────────────────────
-- own(..., kit) returns a stand-in with the Part fields the moves write (Size, CFrame, Transparency, Color, Material)
-- and read (Position), forwarded to a pooled kit mesh fitted to the same box, or to a flat light ribbon. No call
-- site's motion changes. Without the pool or MeshKit it is the old plain Part.
--   slab     SlabTorn (snow facets; Snow/SmoothPlastic set after acquire)   menhir  Menhir (glacier wall slabs)
--   boulder  BoulderAngular (snow crests, frost crust and shell, debris)    shard   Shard along the long axis
--   beam     Neon BeamCylinder along the long axis, a third wider            disc    RimDisc for a Cylinder part's disc
--   plate    RimDisc for a flat Block (its Y the thickness)
--   pane     GlassPane, the box's thinnest axis its thickness (Neon, or SmoothPlastic for a dark plate)
--   icepane  pane at 0.6 of the block's opacity (translucent Ice panes)
--   ribbon   a flat untextured light ribbon (Beam) in the box's X-Z plane, along Z, X wide
local KIT_MESH = { slab = "SlabTorn", menhir = "Menhir", boulder = "BoulderAngular", shard = "Shard", beam = "BeamCylinder",
	disc = "RimDisc", plate = "RimDisc", pane = "GlassPane", icepane = "GlassPane" }
-- An ice pane drawn Neon at its block's opacity reads as a solid white column; at 0.6 of it, as clear ice (R).
local KIT_ALPHA = { icepane = 0.6 }
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local RIBBON_EMISSION, RIBBON_BRIGHTNESS = 0.6, 4 -- as S19's fan ribbons (G05): matched Neon blocks at the same alpha

-- The box's longest axis turned onto local Y (kit meshes with a long axis stand along Y).
local function longY(cf, size)
	if size.Y >= size.X and size.Y >= size.Z then
		return cf, size
	elseif size.X >= size.Z then
		return cf * CFrame.Angles(0, 0, math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
	end
	return cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
end

-- The box's thinnest axis turned onto local Z (a pane's thickness).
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
	if d.kit == "ribbon" then
		local r = d.r
		if t >= 0.995 or cf == PARK then
			r.beam.Enabled = false
			return
		end
		local half = size.Z * 0.5
		r.a0.WorldCFrame = cf * CFrame.new(0, size.Y * 0.5, -half) * CFrame.Angles(0, 0, math.pi / 2) -- X = the box's up
		r.a1.WorldCFrame = cf * CFrame.new(0, size.Y * 0.5, half) * CFrame.Angles(0, 0, math.pi / 2)
		r.beam.Width0, r.beam.Width1 = size.X, size.X
		r.beam.Transparency = NumberSequence.new(t)
		r.beam.Enabled = true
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
	if d.kit == "beam" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	elseif d.kit == "shard" then
		mcf, msize = longY(cf, size)
	elseif d.kit == "disc" then
		-- a Roblox Cylinder runs along X: the disc's thickness (RimDisc Y) goes onto the part's X
		mcf = cf * CFrame.Angles(0, 0, -math.pi / 2)
		msize = Vector3.new(size.Y, size.X, size.Z)
	elseif d.kit == "pane" or d.kit == "icepane" then
		mcf, msize = thinZ(cf, size)
		msize = Vector3.new(msize.X, msize.Y, math.max(0.3, msize.Z))
	elseif d.kit == "menhir" then
		-- a Menhir tapers: widen so neighbouring slabs still close into one wall, as the blocks did
		msize = Vector3.new(size.X * 1.35, size.Y, size.Z)
	elseif d.kit == "slab" then
		-- the torn edges and notched crest lose cover against a block: overlap a little (S32, F4a)
		msize = Vector3.new(size.X * 1.12, size.Y * 1.06, size.Z)
	end
	h:SetSize(msize)
	h:PivotTo(mcf * CFrame.new(MeshKit.PivotLocal(name, msize)))
	local k = KIT_ALPHA[d.kit]
	h:SetTransparency(if k then 1 - (1 - t) * k else t)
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

local function standMaterial(d, v)
	if d.kit == "pane" or d.kit == "icepane" then
		return if v == Enum.Material.SmoothPlastic then v else Enum.Material.Neon -- Ice on the thin kit pane reads hollow (S48)
	elseif d.kit == "beam" then
		return Enum.Material.Neon
	end
	return v
end

Stand.__newindex = function(self, k, v)
	local d = rawget(self, "_d")
	if not KIT_FIELDS[k] or d[k] == v then
		return
	end
	d[k] = v
	if k == "Color" then
		if d.r then
			d.r.beam.Color = ColorSequence.new(v)
		elseif d.h and not d.h.released then
			d.h.Part.Color = v
		end
		return
	elseif k == "Material" then
		if d.h and not d.h.released then
			d.h.Part.Material = standMaterial(d, v)
		end
		return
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
	if d.r then
		d.r.beam:Destroy()
		d.r.a0:Destroy()
		d.r.a1:Destroy()
		d.r = nil
	end
end

-- A stand-in for pool owner `castId` (a cast, or a hook's frost group), nil when it cannot be made.
local function kitOwn(castId, quality, kit, color, material)
	local d = { kit = kit, Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color or STEEL, Material = material }
	if kit == "ribbon" then
		local terrain = Workspace:FindFirstChildOfClass("Terrain")
		if not terrain then
			return nil
		end
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Name, a1.Name = "L03Ribbon", "L03Ribbon"
		a0.Parent, a1.Parent = terrain, terrain
		local beam = Instance.new("Beam")
		beam.Name = "L03Ribbon"
		beam.Texture = ""
		beam.Color = ColorSequence.new(d.Color)
		beam.FaceCamera, beam.Segments, beam.CurveSize0, beam.CurveSize1 = false, 1, 0, 0
		beam.LightInfluence, beam.LightEmission, beam.Brightness = 0, RIBBON_EMISSION, RIBBON_BRIGHTNESS
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Enabled = false
		beam.Parent = a0
		d.r = { beam = beam, a0 = a0, a1 = a1 }
	else
		local name = KIT_MESH[kit]
		local entry = name and MeshKit and MeshKit.Get(name)
		if not (entry and Pool) then
			return nil
		end
		local energy = entry.kind == "energy"
		local ok, h = pcall(Pool.Acquire, name, {
			castId = castId,
			quality = quality,
			lifetime = 120, -- a leak guard only: casts and frost groups release on their own clocks
			cframe = PARK,
			color = d.Color,
			material = if energy then Enum.Material.Neon else Enum.Material.SmoothPlastic,
			outline = false,
			transparency = 1,
		})
		if not ok or not h then
			stats.meshDenied += 1
			return nil
		end
		d.h = h
		h.Part.Material = standMaterial(d, material or Enum.Material.SmoothPlastic)
		h.Part.Color = d.Color
		h:SetTransparency(1)
	end
	return setmetatable({ _d = d }, Stand)
end

-- own(st, shape, color, material, size, kit): a part for this cast, released at End (a kit stand-in when `kit`).
local function own(st, shape, color, material, size, kit)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
	end
	if kit then
		local k = kitOwn(st.castId, st.quality, kit, color, material)
		if k then
			k.Size = size or Vector3.one
			st.ownCount += 1
			table.insert(st.own, k)
			return k
		end
	end
	local p = newOwn(shape)
	p.Color = color or STEEL
	p.Material = material or Enum.Material.SmoothPlastic
	p.Reflectance = 0
	p.Size = size or Vector3.one
	p.Transparency = 1
	p.CFrame = PARK
	st.ownCount += 1
	table.insert(st.own, p)
	return p
end

-- A flat disc of `radius` lying on the floor at `at` (Roblox cylinders run along X).
local function placeDisc(p, at, radius, thick)
	p.Size = Vector3.new(thick or 0.2, 2 * radius, 2 * radius)
	p.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, rad(90))
end

-- ── Law 11: inside a live enemy warning, species parts keep 35% opacity ─────────────────────────────────────────
-- S13's per-part pass (batch 1): every frame, after the elements have posed this cast, each pooled mesh and own part whose
-- bottom is below floor + LAW11_LOW keeps at most GroundReaction's warning opacity, tested at its column no lower than
-- the floor (B7). The element sets the unfaded value each frame; a part its element left alone gets it back first.
local LAW11_LOW = 4.5 -- the gate counts bottoms under its warning floor + 4; the cast floor can sit a little lower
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

-- The emitting point: the pet's CastOrigin (on the right wing) or the avatar's casting hand (the same point as
-- PetController.GetSocket(userId, "Hand")).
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

-- ── Cast performance: the AtlasPetRig harrier ────────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, a root motion can lift or bank the whole body, and `world` carries the whole bird to a flight frame (R's hover,
-- Q's passes). Model axes: -Z forward, +X right. Positive pitch raises the front of a group (a leg's foot swings
-- forward); positive yaw turns it left (a wing sweeps forward with spread(+yaw)); positive roll lifts a right wing's tip
-- (negative lifts the left's).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", tail = "Tail", emitter = "Emitter",
	wingL = "WingL", wingR = "WingR", legL = "LegL", legR = "LegR",
})
L03.CHANNEL = CHANNEL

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
	-- Loose model parts (root, label carrier) travel with `world` moves; they are not in any group.
	local loose = {}
	local grouped = {}
	for _, g in groups do
		grouped[g.pivot] = true
		for _, piece in g.pieces do
			grouped[piece] = true
		end
	end
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and not grouped[d] then
			table.insert(loose, d)
		end
	end
	rig = { model = model, groups = groups, byName = {}, parts = parts, frames = table.create(count), count = count, loose = loose }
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

-- motion = { root = CFrame (model space, about rootPivot), rootPivot = Vector3 (model space), world = CFrame (the model
-- frame to carry the whole bird to), [group] = CFrame }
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
	local worldDelta = nil
	if motion.world then
		worldDelta = motion.world * modelFrame:Inverse()
		rootDelta = worldDelta * rootDelta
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
	if worldDelta and #rig.loose > 0 then
		local looseFrames = table.create(#rig.loose)
		for i, part in rig.loose do
			looseFrames[i] = worldDelta * part.CFrame
		end
		Workspace:BulkMoveTo(rig.loose, looseFrames, Enum.BulkMoveMode.FireCFrameChanged)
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

-- Glide offset: slide the whole body forward (model -Z) and bank it (roll), w = 0..1.
local function glide(motion, forward, bank, w)
	if w > 0.001 then
		w = math.min(w, 1.5)
		motion.root = (motion.root or CFrame.identity) * CFrame.new(0, 0, -forward * w) * rot(0, 0, bank * w)
	end
end

-- Wingbeat: both wings flap about the body's long axis at `hz`, `amp` degrees.
local function flap(motion, t, amp, w, hz)
	if w <= 0.001 then
		return
	end
	local s = math.sin(t * 2 * math.pi * (hz or 2))
	pose(motion, "wingR", rot(0, 0, amp * s), w)
	pose(motion, "wingL", rot(0, 0, -amp * s), w)
end

-- Wings swept (yaw: + forward, - back) and raised (roll), w = 0..1.
local function spread(motion, yaw, raise, w)
	pose(motion, "wingR", rot(0, yaw, raise), w)
	pose(motion, "wingL", rot(0, -yaw, -raise), w)
end

-- Wings folded along the back (landed, still).
local function fold(motion, w)
	spread(motion, -74, -10, w)
end

local function legsTuck(motion, w)
	pose(motion, "legL", rot(-55, 0, 0), w)
	pose(motion, "legR", rot(-55, 0, 0), w)
end

local function legsReach(motion, w)
	pose(motion, "legL", rot(28, 0, 0), w)
	pose(motion, "legR", rot(28, 0, 0), w)
end

-- Carry the whole bird to `goal` (a world frame for the model's PrimaryPart), blended by w from its follow frame.
local function flyTo(motion, model, goal, w)
	if w <= 0.001 or not model or not model.PrimaryPart then
		return
	end
	local here = model.PrimaryPart.CFrame
	motion.world = here:Lerp(goal, clamp01(w))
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
	if st.panes and SoftPane then
		pcall(SoftPane.End, st.panes)
		st.panes = nil
	end
	for _, p in st.own do
		law11Own[p] = nil
		releaseOwn(p)
	end
	table.clear(st.own)
	if calm and calm.st == st then
		calm.done = true
		calm = nil
	end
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
-- Hand / wing flare at release: a white flare and frost off the emitting socket (avatar hand or the pet's CastOrigin).
local function sourceFlare(st, size)
	local at = sourcePoint(st)
	if at then
		burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(at), size = size or 5, lifetime = 0.25, brightness = 2 })
		if st.quality == "Full" then
			sburst(st, "CyanTrace", { at = cameraFacing(at), size = (size or 5) * 2.4, lifetime = 0.6 })
		end
	end
end

-- Hanging frost: shard crystals that appear where a still-air sheet passes and hang motionless, twinkling white, until
-- they fade (the roster's "turns the dust in it to hanging frost"). spec = { points = { {pos, born} }, t1 }
local function hangingFrost(st, points, fadeFrom, fadeTo)
	local crystals = {}
	for i, p in points do
		local hot = i % 3 == 0
		local size = Vector3.new(0.7, 2.2 + 1.4 * hash(i * 2.1), 0.75)
		local h = mesh(st, "Shard", { material = Enum.Material.Neon, color = if hot then CORE else CYAN_HOT, outline = false, size = size })
		if h then
			table.insert(crystals, { h = h, size = size, pos = p.pos, born = p.born, spin = hash(i * 7.7) * 360, tilt = 20 + 40 * hash(i * 3.3) })
		end
	end
	return function(t)
		local fade = window(t, fadeFrom, fadeTo)
		local shown = 0
		for _, c in crystals do
			if t < c.born then
				c.h:SetTransparency(1)
			else
				local k = easeOut(window(t, c.born, c.born + 0.08), 2)
				c.h:SetSize(c.size * math.max(0.05, k))
				c.h:PivotTo(CFrame.new(c.pos) * rot(c.tilt, c.spin, 0))
				c.h:SetTransparency(math.clamp(0.05 + fade * 1.05, 0, 1))
				shown += 1
			end
		end
		return shown * (1 - fade)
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

-- A still-air pane: a pale ice-frost fill with a white-hot top rim, frost side rims and a thin cyan base line.
local function stillPane(st, fill)
	if SoftPane and SoftPane.Ready() then
		if not st.panes then
			st.panes = SoftPane.New({ castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = PALE, rim = CORE, edge = SNOW, base = CYAN,
				onError = noteError })
		end
		local ok, soft = pcall(SoftPane.Add, st.panes, { colour = fill or PALE, shell = 0.3 })
		if ok and soft then
			return { soft = soft }
		elseif not ok then
			noteError(soft)
		end
	end
	return {
		fill = own(st, "Block", fill or PALE, Enum.Material.Neon, Vector3.new(8, 9, 0.5)),
		top = own(st, "Block", CORE, Enum.Material.Neon, Vector3.new(1, 0.4, 0.5)),
		left = own(st, "Block", SNOW, Enum.Material.Neon, Vector3.new(0.3, 1, 0.45)),
		right = own(st, "Block", SNOW, Enum.Material.Neon, Vector3.new(0.3, 1, 0.45)),
		base = own(st, "Block", CYAN, Enum.Material.Neon, Vector3.new(1, 0.18, 0.5)),
	}
end

-- Place a pane standing on the floor at `base` (bottom centre), facing `normal`, `width` x `height`, alpha `a`.
local function placePane(pane, base, normal, width, height, a)
	if pane.soft then
		-- the block pane's fades: fill 0.3 + 0.7a, top rim a, side rims 0.1 + a, base line 0.05 + a
		if a >= 0.99 then
			SoftPane.Hide(pane.soft)
		else
			SoftPane.Place(pane.soft, base, normal, width, height, 1 - a, 1 - a, 0.9 - a, 0.95 - a)
		end
		return
	end
	local cf = CFrame.lookAlong(base, normal)
	local shown = height > 0.3 and a < 0.99
	if pane.fill then
		pane.fill.Size = Vector3.new(width, math.max(0.3, height), 0.5)
		pane.fill.CFrame = cf * CFrame.new(0, height * 0.5, 0)
		pane.fill.Transparency = if shown then math.clamp(0.3 + a * 0.7, 0, 1) else 1
	end
	local function set(p, cframe, size, alpha)
		if p then
			p.Size = size
			p.CFrame = cframe
			p.Transparency = if shown then math.clamp(alpha, 0, 1) else 1
		end
	end
	set(pane.top, cf * CFrame.new(0, height, 0), Vector3.new(width * 1.02, 0.7, 0.7), a)
	set(pane.left, cf * CFrame.new(-width * 0.5, height * 0.5, 0), Vector3.new(0.32, height, 0.66), 0.1 + a)
	set(pane.right, cf * CFrame.new(width * 0.5, height * 0.5, 0), Vector3.new(0.32, height, 0.66), 0.1 + a)
	set(pane.base, cf * CFrame.new(0, 0.1, 0), Vector3.new(width, 0.2, 0.7), 0.05 + a)
end

-- M1 beat 1 · Still sheet (WALL L-S): a flat pane of still air 9 tall standing across the short lane slides down it;
-- the dust it passes through hangs behind it as frost.
local function beatSheet(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length, width = fp.length or 42.5, fp.width or 13.6
	local travelEnd = st.contactAt + math.max(0.12, sweepOf(st))
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.28)
	local pane = stillPane(st, PALE)
	local echoes = { { k = 0.3, pane = stillPane(st, STEEL) }, { k = 0.65, pane = stillPane(st, STEEL) } }
	local points = {}
	local nHang = if st.quality == "Reduced" then 6 else 14
	for i = 1, nHang do
		local d = 2 + (length - 3) * (0.08 + 0.9 * hash(i * 4.1))
		points[i] = { pos = origin + dir * d + right * (hash(i * 1.9) - 0.5) * width * 0.85 + UP * (1 + 7 * hash(i * 6.3)),
			born = st.releaseAt + 0.02 + 0.07 * clamp01(d / length) }
	end
	addLayer(st, (function()
		local fn = hangingFrost(st, points, travelEnd + 0.1, st.tailUntil)
		return function(t)
			stamp(st, "frost", fn(t))
			return t < st.tailUntil + 0.05
		end
	end)())
	local flared, struck = false, false
	local puffs = 0
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not flared then
			flared = true
			sourceFlare(st, 5)
			cue("StillSheet", st, origin)
		end
		if t >= st.contactAt - 0.01 and not struck then
			-- the contact flash sits on the sheet itself (the brightest pixels belong to the hero at contact)
			struck = true
			burst(st, "Energy", "MuzzleFlare", { at = function()
				return cameraFacing(origin + dir * (1.5 + (length - 2.5) * window(st.t or t, st.contactAt, travelEnd)) + UP * 5)
			end, size = 11, lifetime = 0.22, brightness = 2.2, color = TINT_PALE })
		end
		local rise = easeOut(window(t, st.releaseAt - 0.08, st.contactAt + 0.02), 2)
		local k = window(t, st.contactAt, travelEnd)
		local fade = window(t, travelEnd, fadeEnd)
		local d = 1.5 + (length - 2.5) * k
		local h = 9 * rise
		placePane(pane, origin + dir * d, dir, width * 0.96, h, fade)
		for _, e in echoes do
			-- a still copy is left standing where the sheet passed; it thins and fades over the tail
			local laid = k >= e.k
			local ea = if laid then 0.35 + 0.65 * window(t, travelEnd + 0.05, st.tailUntil) else 1
			placePane(e.pane, origin + dir * (1.5 + (length - 2.5) * e.k), dir, width * 0.9, 9 * 0.92 * rise, ea)
		end
		stamp(st, "sheet", h * (1 - fade))
		-- frost puffs behind the sheet as it travels
		local want = if st.quality == "Reduced" then 1 else 3
		if puffs < want and k >= puffs / want + 0.1 then
			puffs += 1
			sburst(st, "StillFrost", { at = cameraFacing(origin + dir * math.max(3, d - 2)), size = 22, lifetime = 0.9 })
		end
		return t < fadeEnd + 0.05
	end)
end

-- M1 beat 2 · Still ring (NOVA D-S at the target): an upright ring-sheet 9 tall opens outward from the target point;
-- frost hangs inside it.
local function beatRing(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 13.6
	local travelEnd = st.contactAt + math.max(0.1, sweepOf(st))
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.3)
	local wall = mesh(st, "RingWall", { material = Enum.Material.Neon, color = STEEL, outline = true, outlineColor = SLATE, size = Vector3.new(4, 9, 4) })
	local rim = mesh(st, "RingWall", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(4, 0.8, 4) })
	local base = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = CYAN, outline = false, size = Vector3.new(4, 0.25, 4) })
	local points = {}
	local nHang = if st.quality == "Reduced" then 5 else 10
	for i = 1, nHang do
		local a = hash(i * 3.7) * 2 * math.pi
		local r = radius * (0.2 + 0.7 * hash(i * 5.1))
		points[i] = { pos = origin + (dir * math.cos(a) + right * math.sin(a)) * r + UP * (1.2 + 6.5 * hash(i * 8.3)),
			born = st.releaseAt + 0.02 + 0.07 * (r / radius) }
	end
	addLayer(st, (function()
		local fn = hangingFrost(st, points, travelEnd + 0.12, st.tailUntil)
		return function(t)
			stamp(st, "frost", fn(t))
			return t < st.tailUntil + 0.05
		end
	end)())
	local popped = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not st.flared then
			st.flared = true
			sourceFlare(st, 4.5)
		end
		if t >= st.contactAt - 0.02 and not popped then
			popped = true
			cue("StillRing", st, origin)
			sburst(st, "StillFrost", { at = cameraFacing(origin), size = 30, lifetime = 0.95 })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(origin + UP * 0.2), size = radius * 2, lifetime = 0.45, color = TINT_STEEL })
		end
		local k = easeOut(window(t, st.contactAt - 0.03, travelEnd), 1.8)
		local fade = window(t, travelEnd + 0.05, fadeEnd)
		local r = 1.5 + (radius * 0.98 - 1.5) * k
		local h = 9 * smooth(window(t, st.contactAt - 0.05, st.contactAt + 0.06)) * (1 - 0.25 * fade)
		if wall then
			if h < 0.3 then
				wall:SetTransparency(1)
			else
				wall:SetSize(Vector3.new(2 * r, h, 2 * r))
				wall:PivotTo(CFrame.new(origin))
				wall:SetTransparency(math.clamp(0.12 + fade * 0.9, 0, 1))
			end
		end
		if rim then
			if h < 0.3 then
				rim:SetTransparency(1)
			else
				rim:SetSize(Vector3.new(2 * r * 1.01, 0.7, 2 * r * 1.01))
				rim:PivotTo(CFrame.new(origin + UP * (h - 0.35)))
				rim:SetTransparency(math.clamp(0.02 + fade * 1.1, 0, 1))
			end
		end
		if base then
			if h < 0.3 then
				base:SetTransparency(1)
			else
				base:SetSize(Vector3.new(2 * r * 1.02, 0.25, 2 * r * 1.02))
				base:PivotTo(CFrame.new(origin + UP * 0.08))
				base:SetTransparency(math.clamp(0.55 + fade * 0.5, 0, 1))
			end
		end
		stamp(st, "ring", h * (1 - fade))
		return t < fadeEnd + 0.05
	end)
end

-- M1 beat 3 (finisher) · Still wave (WAVE F-M): a wide curved sheet 13 tall flies out across the fan with a white-hot
-- crest; frost hangs in a band behind it.
local function beatWave(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local reach = fp.radius or 28.8
	local angle = fp.angle or 140
	local width = 2 * reach * math.sin(rad(angle * 0.5))
	local travelEnd = st.contactAt + math.max(0.15, sweepOf(st))
	local fadeEnd = math.min(st.tailUntil, travelEnd + 0.32)
	local outer = mesh(st, "WaveFront", { material = Enum.Material.Neon, color = STEEL, outline = true, outlineColor = SLATE, size = Vector3.new(12, 6, 4) })
	local crest = mesh(st, "WaveCurl", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(10, 4, 4) })
	local line = mesh(st, "CrescentThin", { material = Enum.Material.Neon, color = CYAN, outline = false, size = Vector3.new(12, 0.3, 4) })
	local points = {}
	local nHang = if st.quality == "Reduced" then 8 else 18
	for i = 1, nHang do
		local a = rad((hash(i * 2.9) - 0.5) * angle * 0.9)
		local ray = dir * math.cos(a) + right * math.sin(a)
		local d = reach * (0.25 + 0.7 * hash(i * 6.7))
		points[i] = { pos = origin + ray * d + UP * (1.2 + 10 * hash(i * 4.4)), born = st.releaseAt + 0.02 + 0.07 * (d / reach) }
	end
	addLayer(st, (function()
		local fn = hangingFrost(st, points, travelEnd + 0.15, st.tailUntil)
		return function(t)
			stamp(st, "frost", fn(t))
			return t < st.tailUntil + 0.05
		end
	end)())
	local released, puffs = false, 0
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 7)
			cue("StillWave", st, origin)
		end
		if t < st.releaseAt - 0.06 then
			hide(outer)
			hide(crest)
			hide(line)
			return true
		end
		local k = easeOut(window(t, st.contactAt - 0.02, travelEnd), 1.7)
		local fade = window(t, travelEnd, fadeEnd)
		local dist = 3 + (reach - 4.5) * k
		local chord = math.max(8, width * (0.3 + 0.7 * k) * (dist / reach) ^ 0.35)
		local h = 14.5 * smooth(window(t, st.releaseAt - 0.06, st.contactAt + 0.04)) * (1 - 0.3 * fade)
		local depth = math.max(3, dist * 0.3)
		local base = CFrame.lookAlong(origin + dir * dist + UP * 0.1, dir)
		local pivot = base * CFrame.new(0, 0, depth * 0.9)
		if outer then
			outer:SetSize(Vector3.new(chord, h, depth))
			outer:PivotTo(pivot)
			outer:SetTransparency(math.clamp(0.12 + fade * 1.0, 0, 1))
		end
		if crest then
			crest:SetSize(Vector3.new(chord * 0.94, h * 0.42, depth * 0.8))
			crest:PivotTo(base * CFrame.new(0, h * 0.62, depth * 0.55))
			crest:SetTransparency(math.clamp(0.05 + fade * 1.2, 0, 1))
		end
		if line then
			line:SetSize(Vector3.new(chord * 1.02, 0.3, depth * 1.1))
			line:PivotTo(base * CFrame.new(0, 0.1, depth * 0.5))
			line:SetTransparency(math.clamp(0.1 + fade * 1.1, 0, 1))
		end
		stamp(st, "wave", chord * h * (1 - fade))
		local want = if st.quality == "Reduced" then 1 else 3
		if puffs < want and k >= puffs / want + 0.15 then
			puffs += 1
			local a = rad((puffs - (want + 1) / 2) * angle * 0.28)
			local ray = dir * math.cos(a) + right * math.sin(a)
			sburst(st, "StillFrost", { at = cameraFacing(origin + ray * dist * 0.85), size = 36, lifetime = 1.0 })
		end
		return t < fadeEnd + 0.05
	end)
end

function Moves.M1(st)
	local beat = st.beat or 1
	if beat == 1 then
		beatSheet(st)
	elseif beat == 2 then
		beatRing(st)
	else
		beatWave(st)
	end
	-- Performance: three silent glides. The wings carry every sheet; the body banks into each glide.
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.14, 0.25)
		local active = math.max(load, strike)
		pose(motion, "spine", rot(-10, 0, 0), active) -- nose down into the glide
		pose(motion, "head", rot(8, 0, 0), active)
		legsTuck(motion, active)
		if beat == 1 then
			spread(motion, -14, 18, load)
			spread(motion, 12, -4, strike)
			glide(motion, 3, 14, strike)
			lift(motion, 0.8, load)
		elseif beat == 2 then
			spread(motion, -14, 18, load)
			spread(motion, 12, -4, strike)
			glide(motion, 3, -14, strike)
			pose(motion, "tail", rot(-14, 0, 0), strike)
			lift(motion, 0.8, load)
		else
			-- the finisher: wings swept far back and high, then a full forward sweep that lays the wide sheet
			spread(motion, -30, 36, load)
			spread(motion, 34, -10, strike)
			pose(motion, "tail", rot(-20, 0, 0), strike)
			lift(motion, 1.8, load)
			glide(motion, 4, 0, strike)
		end
	end
end

-- E · Quiet squall (DOMAIN D-M at the target): faceted snow spinning in a dome 30 tall over the target; it stops dead
-- (the facets freeze to glacier ice, every flake hangs), then drops as ice and shatters (the damaging frame).
function Moves.E(st)
	local center, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = (fp.radius or 22) * 0.98
	local H = 30
	local reduced = st.quality == "Reduced"
	local stopAt = st.releaseAt - 0.24 -- it stops dead
	local formEnd = st.windupAt + (stopAt - st.windupAt) * 0.6
	st.floorY = center.Y
	local RINGS = if reduced then { { 14, 7 }, { 38, 6 }, { 62, 4 } } else { { 12, 12 }, { 34, 10 }, { 56, 8 }, { 76, 5 } }
	local facets = {}
	for j, ring in RINGS do
		local phi = rad(ring[1])
		local n = ring[2]
		local spinDir = if j % 2 == 0 then -1 else 1
		for i = 1, n do
			local hot = (not reduced) or ((j == 1 or j == 2) and i % 2 == 0)
			local dark = if reduced then j == 1 else j <= 2
			local f = {
				ring = j, phi = phi, n = n, i = i, a0 = (i - 1) / n * 2 * math.pi + j * 0.37, spinDir = spinDir, seed = hash(j * 31 + i),
				part = own(st, "Block", if i % 3 == 0 then PALE else SNOW, Enum.Material.Snow, Vector3.new(1, 1, 0.8), "slab"),
				edge = if hot then own(st, "Block", CORE, Enum.Material.Neon, Vector3.new(1, 0.28, 0.9), "beam") else nil,
				-- the facet's inner face: storm slate (the dark value, seen through the culled near arc)
				inner = if dark then own(st, "Block", SLATE, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 0.3), "pane") else nil,
			}
			table.insert(facets, f)
		end
	end
	-- hanging flakes: spin with the squall, stop dead in the air, then drop as ice with the facets
	local flakes = {}
	for i = 1, if reduced then 8 else 12 do
		flakes[i] = { a = hash(i * 4.3) * 2 * math.pi, r = radius * (0.2 + 0.5 * hash(i * 7.9)), y = 3 + 19 * hash(i * 2.2),
			seed = hash(i * 5.1), part = own(st, "Block", CORE, Enum.Material.Neon, Vector3.new(0.7, 1.3, 0.7), "shard") }
	end
	local cap = own(st, "Cylinder", SNOW, Enum.Material.Snow, Vector3.new(0.8, 8, 8), "disc")
	local capEdge = own(st, "Cylinder", CORE, Enum.Material.Neon, Vector3.new(0.3, 8.6, 8.6), "disc")
	local print = mesh(st, "DiscRipple", { material = Enum.Material.Neon, color = STEEL, outline = false, size = Vector3.new(4, 0.2, 4) })
	local seam = mesh(st, "RingWall", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(4, 0.9, 4) })
	local squall = nil
	local stopped, dropped, landed = false, false, false
	local G_DROP = 2 * H / (0.34 * 0.34)
	-- spin angle: speeds up while the squall forms, then holds still from stopAt
	local function spinAngle(t)
		local s = math.clamp(t, st.windupAt, stopAt) - st.windupAt
		return 2.4 * s ^ 1.35
	end
	local camAway = towardCamera(center)
	addLayer(st, function(t)
		if t >= st.windupAt + 0.05 and not squall then
			squall = sburst(st, "SquallSnow", { at = function()
				return cameraFacing(center + UP * 14)
			end, size = 62, loopFor = math.max(0.2, stopAt - t), color = TINT_PALE, passes = if reduced then { "dark", "emissive" } else nil })
			if not squall then
				squall = false
			end
			cue("SquallForms", st, center)
		end
		if t >= stopAt and not stopped then
			stopped = true
			if squall then
				stopFlip(squall)
			end
			cue("SquallStops", st, center)
			-- every flake hangs: frost appears motionless through the dome
			sburst(st, "StillFrost", { at = cameraFacing(center + UP * 4), size = 52, lifetime = 1.0, color = TINT })
			if not reduced then
				sburst(st, "StillFrost", { at = cameraFacing(center + UP * 16), size = 44, lifetime = 1.0, color = TINT })
			end
		end
		if t >= st.releaseAt - 0.02 and not dropped then
			dropped = true
			sourceFlare(st, 7)
			cue("SquallDrops", st, center)
		end
		if t >= st.contactAt - 0.01 and not landed then
			landed = true
			cue("IceLands", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.2), size = radius * 2.05, lifetime = 0.6, color = TINT_STEEL })
			local spots = if reduced then 2 else 5
			for k = 1, spots do
				local a = (k - 1) / spots * 2 * math.pi + 0.5
				local at = if k == 1 then center else center + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.7
				if (at - center).Magnitude < 1 or (dir * math.cos(a) + right * math.sin(a)):Dot(camAway) < 0.6 then
					sburst(st, "IceDrop", { at = cameraFacing(at), size = if k == 1 then 120 else 96, lifetime = 1.2, color = TINT_STEEL })
				end
			end
		end
		local spin = spinAngle(t)
		local form = smooth(window(t, st.windupAt, formEnd))
		local frozen = window(t, stopAt, stopAt + 0.12)
		local fadeLate = window(t, st.contactAt + 0.55, st.tailUntil)
		local tallest = 0
		for _, f in facets do
			local p = f.part
			if not p then
				continue
			end
			local a = f.a0 + f.spinDir * spin
			local ray = dir * math.cos(a) + right * math.sin(a)
			local ringR = radius * math.cos(f.phi)
			local y = H * math.sin(f.phi)
			-- formation: facets fly in from outside and below, spiralling
			local inK = clamp01(form * 1.25 - f.seed * 0.25)
			local rr = ringR * (1 + 0.45 * (1 - inK))
			local yy = y * (0.55 + 0.45 * inK)
			local w = 2 * math.pi * ringR / f.n * 0.84
			local hgt = H * rad(22) * 0.95
			local normal = (ray * math.cos(f.phi) / radius + UP * math.sin(f.phi) / H).Unit
			local fall = 0
			local onFloor = false
			if t >= st.releaseAt then
				local dt = t - st.releaseAt
				fall = 0.5 * G_DROP * dt * dt
				if fall >= yy then
					onFloor = true
				end
			end
			-- cull the near arc in the camera cone: the dome is an object beyond the caster, open toward the camera
			local culled = ray:Dot(camAway) > math.cos(rad(58)) and f.ring <= 3
			if inK <= 0.02 or culled then
				p.Transparency = 1
				if f.edge then
					f.edge.Transparency = 1
				end
				if f.inner then
					f.inner.Transparency = 1
				end
				continue
			end
			if frozen > 0 and p.Material ~= Enum.Material.SmoothPlastic then
				-- it stops dead: the snow facets freeze to opaque glacier ice
				p.Material = Enum.Material.SmoothPlastic
				p.Color = if (f.i + f.ring) % 2 == 0 then STEEL else ICE_LIGHT
			end
			local cf
			if onFloor then
				-- landed: a flat ice slab, slid out a little, fading over the tail
				local depth = math.min(hgt * 0.6, 6)
				local out = math.min(radius * 0.97 - depth * 0.5, rr + 0.6 * f.seed)
				cf = CFrame.lookAlong(center + ray * out + UP * 0.35, ray) * rot(90 + 6 * f.seed, 0, 0)
				p.Size = Vector3.new(math.min(w * 0.9, 2 * out * math.sin(math.pi / f.n) * 1.6), depth, 0.6)
				p.Transparency = math.clamp(0.08 + fadeLate * 1.0, 0, 1)
			else
				local pos = center + ray * rr + UP * math.max(0.4, yy - fall)
				cf = CFrame.lookAlong(pos, normal)
				if t >= st.releaseAt then
					cf = cf * rot(-35 * clamp01((t - st.releaseAt) / 0.3), 0, 0) -- tipping as it falls
				end
				p.Size = Vector3.new(w, hgt, 0.8)
				p.Transparency = math.clamp(0.04 + (1 - inK) * 0.9, 0, 1)
				tallest = math.max(tallest, yy - fall + hgt * 0.5)
			end
			p.CFrame = cf
			if f.inner then
				if onFloor then
					f.inner.Transparency = 1
				else
					f.inner.Size = Vector3.new(w * 0.94, hgt * 0.94, 0.3)
					f.inner.CFrame = cf * CFrame.new(0, 0, 0.6) -- just inside the facet (lookAlong: +Z points into the dome)
					f.inner.Transparency = p.Transparency
				end
			end
			if f.edge then
				local e = f.edge
				if onFloor then
					e.Transparency = 1
				else
					e.Size = Vector3.new(w * 1.02, 0.28, 0.9)
					e.CFrame = cf * CFrame.new(0, hgt * 0.5, 0)
					e.Transparency = math.clamp(0.02 + (1 - inK) + 0.3 * (1 - frozen), 0, 1)
				end
			end
		end
		-- the flakes: orbit with the squall, hang motionless from the stop, fall at the release and lie as ice chips
		for _, fl in flakes do
			local fp2 = fl.part
			if fp2 then
				local a = fl.a + spin * (1.3 + fl.seed)
				local ray = dir * math.cos(a) + right * math.sin(a)
				local y = fl.y
				local tumble = if t < stopAt then t * 6 else stopAt * 6
				if t >= st.releaseAt then
					y = math.max(0.4, fl.y - 0.5 * G_DROP * (t - st.releaseAt) ^ 2)
				end
				fp2.CFrame = CFrame.new(center + ray * fl.r + UP * y) * CFrame.Angles(tumble, fl.seed * 6, tumble * 0.5)
				fp2.Color = if t >= stopAt then CYAN_HOT else CORE
				fp2.Transparency = if form < 0.2 then 1 else math.clamp(0.05 + fadeLate, 0, 1)
			end
		end
		-- the cap: a flat snow plate at the dome's top (it carries the 30-stud height)
		local capY = H * (0.55 + 0.45 * form)
		local capFall = if t >= st.releaseAt then 0.5 * G_DROP * (t - st.releaseAt) ^ 2 else 0
		if cap then
			if form < 0.05 or capFall >= capY then
				cap.Transparency = 1
			else
				if frozen > 0 then
					cap.Material = Enum.Material.SmoothPlastic
					cap.Color = ICE_LIGHT
				end
				placeDisc(cap, center + UP * (capY - capFall - 0.4), radius * 0.3, 0.8)
				cap.Transparency = math.clamp(0.04 + (1 - form) * 0.9, 0, 1)
				tallest = math.max(tallest, capY - capFall)
			end
		end
		if capEdge then
			if form < 0.05 or capFall >= capY then
				capEdge.Transparency = 1
			else
				placeDisc(capEdge, center + UP * (capY - capFall - 0.05), radius * 0.32, 0.3)
				capEdge.Transparency = math.clamp(0.05 + (1 - form) * 0.9, 0, 1)
			end
		end
		stamp(st, "dome", tallest)
		if seam then
			local on = smooth(window(t, formEnd - 0.1, formEnd + 0.1)) * (1 - window(t, st.contactAt, st.contactAt + 0.3))
			if on <= 0.02 then
				seam:SetTransparency(1)
			else
				seam:SetSize(Vector3.new(2 * radius * 0.97, 0.9 + 1.4 * window(t, stopAt, stopAt + 0.1), 2 * radius * 0.97))
				seam:PivotTo(CFrame.new(center))
				seam:SetTransparency(math.clamp(1 - on, 0, 1))
			end
		end
		if print then
			if t < st.contactAt - 0.02 then
				print:SetTransparency(1)
			else
				print:SetSize(Vector3.new(2 * radius * 1.02, 0.2, 2 * radius * 1.02))
				print:PivotTo(CFrame.new(center + UP * 0.06))
				print:SetTransparency(math.clamp(0.62 + 0.38 * window(t, st.contactAt + 0.2, st.tailUntil), 0, 1))
			end
		end
		return t < st.tailUntil + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.16, 0.45)
		local hush = window(t, stopAt, stopAt + 0.06) * (1 - window(t, st.releaseAt - 0.04, st.releaseAt))
		-- wings high and beating slowly while the squall spins; frozen still at the stop; a hard downstroke at the drop
		spread(motion, 8, 46, load)
		flap(motion, t, 16, load * (1 - hush), 1.6)
		pose(motion, "spine", rot(14, 0, 0), load)
		pose(motion, "tail", rot(-18, 0, 0), load)
		lift(motion, 2.4, load)
		spread(motion, 22, -34, strike)
		pose(motion, "head", rot(-22, 0, 0), strike)
		pose(motion, "spine", rot(-10, 0, 0), strike)
		legsTuck(motion, load + strike)
	end
end

-- F · Thermal theft (BEAM L-L): a wide flat pale band along the lane (no end-on read); curtains of heat shimmer 14
-- tall rise off both lane edges and are drawn into the band and back toward the harrier, losing their colour; the
-- lane floor goes flat grey-blue. Slow by two steps (the hook).
function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length, width = fp.length or 95, fp.width or 26
	local sweep = math.max(0.15, sweepOf(st))
	local travelEnd = st.contactAt + sweep
	local reduced = st.quality == "Reduced"
	local band = own(st, "Block", PALE, Enum.Material.Neon, Vector3.new(1, 0.5, 1), "ribbon")
	local core = own(st, "Block", CORE, Enum.Material.Neon, Vector3.new(1, 0.6, 1), "ribbon")
	local edgeL = own(st, "Block", CYAN, Enum.Material.Neon, Vector3.new(0.35, 0.3, 1), "beam")
	local edgeR = own(st, "Block", CYAN, Enum.Material.Neon, Vector3.new(0.35, 0.3, 1), "beam")
	local flatten = own(st, "Block", STEEL_DEEP, Enum.Material.SmoothPlastic, Vector3.new(1, 0.08, 1))
	local under = own(st, "Block", SLATE, Enum.Material.SmoothPlastic, Vector3.new(1, 0.1, 1))
	local nSide = if reduced then 4 else 8
	local curtains = {}
	for side = -1, 1, 2 do
		for i = 1, nSide do
			local d = 8 + (length - 14) * (i - 1) / math.max(1, nSide - 1)
			local hot = i % 3 == 1
			table.insert(curtains, {
				side = side, d = d, seed = hash(i * 7.3 + side),
				blade = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = if hot then CORE else PALE, outline = true, outlineColor = SLATE, size = Vector3.new(4.6, 14, 1) }),
			})
		end
	end
	local shimmered = 0
	local released = false
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 7)
			cue("ThermalTheft", st, origin)
			burst(st, "Energy", "MuzzleFlare", { at = cameraFacing(origin + dir * 3 + UP * 2.5), size = 14, lifetime = 0.3, color = TINT_PALE })
		end
		local k = easeOut(window(t, st.contactAt - 0.02, travelEnd), 1.5)
		local fade = window(t, st.tailUntil - 0.45, st.tailUntil)
		local len = math.max(0.5, (length - 2) * k)
		local mid = origin + dir * (2 + len * 0.5)
		local shown = t >= st.releaseAt - 0.02
		local function lay(p, size, cf, alpha)
			if p then
				p.Size = size
				p.CFrame = cf
				p.Transparency = if shown then math.clamp(alpha, 0, 1) else 1
			end
		end
		lay(band, Vector3.new(width * 0.76, 0.5, len), CFrame.lookAlong(mid + UP * 2.3, dir), 0.22 + fade)
		lay(core, Vector3.new(1.6, 0.62, len), CFrame.lookAlong(mid + UP * 2.6, dir), 0.02 + fade)
		lay(edgeL, Vector3.new(0.35, 0.3, len), CFrame.lookAlong(mid - right * width * 0.38 + UP * 2.4, dir), 0.08 + fade)
		lay(edgeR, Vector3.new(0.35, 0.3, len), CFrame.lookAlong(mid + right * width * 0.38 + UP * 2.4, dir), 0.08 + fade)
		lay(flatten, Vector3.new(width * 0.98, 0.08, len), CFrame.lookAlong(mid + UP * 0.05, dir), 0.42 + fade * 0.6)
		lay(under, Vector3.new(width * 0.6, 0.1, len), CFrame.lookAlong(mid + UP * 1.2, dir), 0.55 + fade * 0.5)
		stamp(st, "band", if shown then len * (1 - fade) else 0)
		-- the shimmer curtains: rise as the band passes, waver, then lean in and get drawn back toward the source
		local tallest = 0
		for _, c in curtains do
			local h = c.blade
			if not h then
				continue
			end
			local at0 = st.releaseAt + 0.02 + 0.08 * clamp01(c.d / length)
			local up = easeOut(window(t, at0 - 0.04, at0 + 0.12), 2)
			local drawn = smooth(window(t, at0 + 0.25 + 0.1 * c.seed, st.tailUntil - 0.1))
			local hgt = 14 * up * (1 - 0.75 * drawn)
			if hgt < 0.4 then
				h:SetTransparency(1)
				continue
			end
			local d = c.d * (1 - 0.85 * drawn) + 2 * drawn
			local x = c.side * (width * 0.44) * (1 - 0.55 * drawn)
			local sway = math.sin(t * 9 + c.seed * 6) * 6
			local base = CFrame.lookAlong(origin + dir * d + right * x, dir)
			-- lean in toward the band and back toward the harrier as it is drawn
			local cf = base * rot(-14 * drawn, 0, c.side * (12 + 26 * drawn) + sway)
			h:SetSize(Vector3.new(4.6 * (1 - 0.4 * drawn), hgt, 1))
			h:PivotTo(cf)
			h:SetColor(PALE:Lerp(STEEL, drawn))
			h:SetTransparency(math.clamp(0.12 + 0.5 * drawn + fade, 0, 1))
			tallest = math.max(tallest, hgt)
		end
		stamp(st, "shimmer", tallest)
		local want = if reduced then 2 else 6
		if shimmered < want and k >= shimmered / want then
			shimmered += 1
			local side = if shimmered % 2 == 0 then 1 else -1
			local d = 10 + (length - 20) * (shimmered - 1) / math.max(1, want - 1)
			sburst(st, "HeatShimmer", { at = cameraFacing(origin + dir * d + right * side * width * 0.4), size = 60, lifetime = 1.0, color = TINT_PALE })
		end
		return t < st.tailUntil + 0.05
	end)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, st.releaseAt, 0.2, 0.35)
		local hold = window(t, st.releaseAt, st.contactAt + sweep) * (1 - window(t, st.tailUntil - 0.4, st.tailUntil))
		-- it hangs in the air with the wings spread wide and still, head low down the lane, drawing the heat in
		spread(motion, 14, 12, load + hold)
		flap(motion, t, 10, load, 2.2)
		pose(motion, "head", rot(-18, 0, 0), strike + hold)
		pose(motion, "spine", rot(-6, 0, 0), hold)
		pose(motion, "tail", rot(-16, 0, 0), load + hold)
		lift(motion, 2.2, load + hold)
		legsTuck(motion, load + hold)
	end
end

-- ── Frost stand-in harrier (R and Q, when the owner's Stillwind is not out): two wings, a body and a tail ───────
local function ghostHarrier(st)
	return {
		body = mesh(st, "Shard", { material = Enum.Material.Neon, color = PALE, outline = true, outlineColor = SLATE, size = Vector3.new(1.4, 5, 1.6) }),
		wingL = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = PALE, outline = true, outlineColor = SLATE, size = Vector3.new(2.4, 6, 0.6) }),
		wingR = mesh(st, "FeatherBlade", { material = Enum.Material.Neon, color = PALE, outline = true, outlineColor = SLATE, size = Vector3.new(2.4, 6, 0.6) }),
	}
end

local function placeGhost(g, cf, flapDeg, folded, alpha)
	if not g then
		return
	end
	if alpha >= 0.99 then
		hide(g.body)
		hide(g.wingL)
		hide(g.wingR)
		return
	end
	if g.body then
		g.body:PivotTo(cf * CFrame.new(0, 1.4, 0) * rot(-90, 0, 0))
		g.body:SetTransparency(alpha)
	end
	local spanYaw = if folded then 70 else 0
	if g.wingR then
		g.wingR:PivotTo(cf * CFrame.new(0.6, 1.6, 0) * rot(0, spanYaw, -90 + flapDeg))
		g.wingR:SetTransparency(alpha)
	end
	if g.wingL then
		g.wingL:PivotTo(cf * CFrame.new(-0.6, 1.6, 0) * rot(0, -spanYaw, 90 - flapDeg))
		g.wingL:SetTransparency(alpha)
	end
end

-- R · Hover hush (PILLAR D-M at the target): the harrier climbs to hover 30 studs over the disc; a ring of still-air
-- panes comes down under it from a frost halo, edged on the floor by a ring of frost spikes. Stun (the hook stops
-- every enemy at once). The near arc is culled in the camera cone.
function Moves.R(st)
	local center, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 22
	local reduced = st.quality == "Reduced"
	-- It hovers at 30 studs; when the disc is close to the follow camera, 30 would leave the frame top, so the hover
	-- (and the pillar under it) drops until the harrier stays in view, never below 16 (recorded: kit "30").
	local HOVER = 30
	do
		local camera = Workspace.CurrentCamera
		if camera then
			for h = 30, 16, -1 do
				HOVER = h
				local v, onScreen = camera:WorldToViewportPoint(center + UP * (h + 6))
				if onScreen and v.Y > camera.ViewportSize.Y * 0.16 then
					break
				end
			end
		end
	end
	st.hover = HOVER
	st.floorY = center.Y
	local nPanes = if reduced then 10 else 16
	local panes = {}
	for i = 1, nPanes do
		local a = (i - 0.5) / nPanes * 2 * math.pi
		panes[i] = {
			a = a,
			fill = own(st, "Block", if i % 2 == 0 then STEEL else PALE, Enum.Material.Ice, Vector3.new(6, 30, 0.5), "icepane"),
			edge = own(st, "Block", if i % 2 == 0 then CORE else CYAN_HOT, Enum.Material.Neon, Vector3.new(0.35, 1, 0.55), "beam"),
		}
	end
	local nSpikes = if reduced then 8 else 14
	local spikes = {}
	for i = 1, nSpikes do
		spikes[i] = { a = (i - 0.25) / nSpikes * 2 * math.pi, seed = hash(i * 9.1),
			h = mesh(st, "SpikeSingle", { material = Enum.Material.Neon, color = if i % 2 == 0 then SNOW else PALE, outline = true, outlineColor = SLATE, size = Vector3.new(1.2, 4.5, 1.2) }) }
	end
	local halo = mesh(st, "SigilRing", { material = Enum.Material.Neon, color = CYAN, outline = false, size = Vector3.new(8, 0.2, 8) })
	local frostRing = mesh(st, "RingWall", { material = Enum.Material.Neon, color = SNOW, outline = false, size = Vector3.new(8, 1.1, 8) })
	local floorSheet = mesh(st, "DiscRipple", { material = Enum.Material.Neon, color = STEEL_DEEP, outline = false, size = Vector3.new(8, 0.2, 8) })
	local shadow = own(st, "Cylinder", SLATE, Enum.Material.SmoothPlastic, Vector3.new(0.2, 2, 2))
	local companion = companionModel(st.userId)
	local ghost = if companion then nil else ghostHarrier(st)
	local camAway = towardCamera(center)
	local released, slammed = false, false
	local tSlam0 = st.releaseAt - 0.02
	local tSlam1 = st.contactAt
	addLayer(st, function(t)
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 6)
			cue("HoverHush", st, center + UP * HOVER)
			burst(st, "Energy", "RingPulse", { at = CFrame.new(center + UP * (HOVER - 1)) * rot(90, 0, 0), size = 18, lifetime = 0.45, color = TINT })
		end
		if t >= st.contactAt - 0.01 and not slammed then
			slammed = true
			cue("StillnessLands", st, center)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.2), size = radius * 2.05, lifetime = 0.6, color = TINT_STEEL })
			for k = 1, if reduced then 1 else 3 do
				local a = (k - 1) / 3 * 2 * math.pi + 0.8
				local at = if k == 1 then center else center + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.5
				sburst(st, "StillFrost", { at = cameraFacing(at), size = 46, lifetime = 1.0 })
			end
		end
		local descend = easeOut(window(t, tSlam0, tSlam1), 2.2)
		local fade = window(t, st.contactAt + 0.7, st.tailUntil)
		local recede = smooth(window(t, st.contactAt + 0.55, st.tailUntil)) -- panes withdraw upward into the halo
		local bottom = HOVER * (1 - descend) + HOVER * recede
		local tallest = 0
		for i, pane in panes do
			local ray = dir * math.cos(pane.a) + right * math.sin(pane.a)
			local culled = ray:Dot(camAway) > -0.2 -- the near half (and a little more) never stands between camera and caster
			local hgt = math.max(0, HOVER - bottom)
			local chord = 2 * radius * math.sin(math.pi / nPanes) * 0.7
			local base = center + ray * radius * 0.97 + UP * bottom
			local cf = CFrame.lookAlong(base, ray)
			if pane.fill then
				if culled or hgt < 0.4 then
					pane.fill.Transparency = 1
				else
					pane.fill.Size = Vector3.new(chord, hgt, 0.5)
					pane.fill.CFrame = cf * CFrame.new(0, hgt * 0.5, 0)
					pane.fill.Transparency = math.clamp(0.16 + fade * 0.9, 0, 1)
				end
			end
			if pane.edge then
				if culled or hgt < 0.4 then
					pane.edge.Transparency = 1
				else
					pane.edge.Size = Vector3.new(0.35, hgt, 0.55)
					pane.edge.CFrame = cf * CFrame.new(chord * 0.5 * (if i % 2 == 0 then 1 else -1), hgt * 0.5, 0)
					pane.edge.Transparency = math.clamp(0.05 + fade, 0, 1)
				end
			end
			if not culled and hgt >= 0.4 then
				tallest = math.max(tallest, bottom + hgt)
			end
		end
		stamp(st, "pillar", if tallest > 0 then HOVER - bottom else 0)
		-- frost spike ring on the floor at the rim, rising as the panes land
		local rise = easeOut(window(t, st.releaseAt, st.contactAt + 0.08), 2.4)
		for _, s in spikes do
			if s.h then
				local ray = dir * math.cos(s.a) + right * math.sin(s.a)
				if rise <= 0.02 or ray:Dot(camAway) > 0.35 then
					s.h:SetTransparency(1)
				else
					local tall = (3.5 + 2.5 * s.seed) * rise * (1 - 0.4 * fade)
					s.h:SetSize(Vector3.new(1.2, tall, 1.2))
					s.h:PivotTo(CFrame.lookAlong(center + ray * radius * 0.9, ray) * rot(-6 - 6 * s.seed, 0, 0))
					s.h:SetTransparency(math.clamp(0.05 + fade * 1.05, 0, 1))
				end
			end
		end
		if frostRing then
			if rise <= 0.02 then
				frostRing:SetTransparency(1)
			else
				frostRing:SetSize(Vector3.new(2 * radius, 1.1 * rise, 2 * radius))
				frostRing:PivotTo(CFrame.new(center))
				frostRing:SetTransparency(math.clamp(0.08 + fade * 1.0, 0, 1))
			end
		end
		if shadow then
			-- the still column's own dark: a slate haze disc on the floor inside it (alpha blended, the palette dark)
			if rise <= 0.02 then
				shadow.Transparency = 1
			else
				placeDisc(shadow, center + UP * 0.3, radius * 0.86 * rise, 0.14)
				shadow.Transparency = math.clamp(0.22 + 0.78 * fade, 0, 1)
			end
		end
		if floorSheet then
			if rise <= 0.02 then
				floorSheet:SetTransparency(1)
			else
				floorSheet:SetSize(Vector3.new(2 * radius * 0.98, 0.2, 2 * radius * 0.98))
				floorSheet:PivotTo(CFrame.new(center + UP * 0.05))
				floorSheet:SetTransparency(math.clamp(0.62 + fade * 0.38, 0, 1))
			end
		end
		-- the halo under the harrier
		local haloOn = window(t, st.windupAt + 0.25, st.releaseAt - 0.05)
		if halo then
			if haloOn <= 0.01 then
				halo:SetTransparency(1)
			else
				local hr = radius * (0.4 + 0.6 * haloOn)
				halo:SetSize(Vector3.new(2 * hr, 0.2, 2 * hr))
				halo:PivotTo(CFrame.new(center + UP * (HOVER - 0.2)) * CFrame.Angles(0, t * 0.6, 0))
				halo:SetTransparency(math.clamp(0.1 + fade * 1.0, 0, 1))
			end
		end
		-- the stand-in harrier hovers over the halo when the owner's Stillwind is not out
		if ghost then
			local on = window(t, st.windupAt, st.windupAt + 0.3) * (1 - window(t, st.tailUntil - 0.4, st.tailUntil))
			placeGhost(ghost, CFrame.lookAlong(center + UP * (HOVER + 1.5), dir), 18 * math.sin(t * 2 * math.pi * 1.4), false, 1 - on)
		end
		return t < st.tailUntil + 0.05
	end)
	st.performAlways = true
	st.perform = function(t, motion, model)
		-- climb to the hover over the disc (blend in over the wind-up), hold through the stillness, glide home in the tail
		local up = smooth(window(t, st.windupAt, st.releaseAt - 0.05))
		local home = smooth(window(t, st.contactAt + 0.6, st.tailUntil))
		local w = up * (1 - home)
		local goal = CFrame.lookAlong(center + UP * (HOVER + 0.6 * math.sin(t * 3)), dir)
		flyTo(motion, model, goal, w)
		spread(motion, 18, 26, w)
		flap(motion, t, 14, w * (1 - window(t, st.releaseAt - 0.1, st.releaseAt + 0.1) * (1 - home)), 1.4)
		pose(motion, "head", rot(-30, 0, 0), w)
		pose(motion, "spine", rot(-8, 0, 0), w)
		pose(motion, "tail", rot(-22, 0, 0), w)
		legsReach(motion, window(t, st.releaseAt - 0.08, st.contactAt) * (1 - home))
		legsTuck(motion, up * (1 - window(t, st.releaseAt - 0.08, st.contactAt)))
	end
end

-- ── Q set piece: Dead calm's field (the world-space fade, hanging debris and the slate sky bank), one per client ─────

local function startCalm(st, center)
	if calm and not calm.done then
		if st.tailUntil > calm.untilAt then
			calm.untilAt = st.tailUntil
		end
		return calm, false
	end
	calm = { st = st, center = center, untilAt = st.tailUntil, done = false }
	return calm, true
end

-- Q · Dead calm (TIME, MULTI: two D-XL stops and three L-S walls at the target).
-- Phase 1 (wind-up, part 1): the wind stops; a grey-blue frost sheet spreads over the field, debris and frost lift and
-- stop dead in the air, a storm-slate cloud bank closes behind the field (the sky), every enemy stops.
-- Phase 2: the harrier crosses the field three times in slow passes (left line, back line, right line), each drawing a
-- thin cyan line on the frost; part 2 re-stops the field. Phase 3: it lands beside the right line and folds its wings;
-- motion returns: the three lines burst into walls of glacier ice 50 tall with white frost rims and slate cores
-- (parts 3-5), the hanging debris drops, then the walls crack and sink.
function Moves.Q(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local p1 = parts[1]
	local dir = (p1 and typeof(p1.direction) == "Vector3" and unitFlat(p1.direction)) or st.direction
	local right = rightOf(dir)
	local center = (p1 and typeof(p1.origin) == "Vector3" and p1.origin) or ((st.origin or Vector3.zero) + dir * 56)
	local radius = (p1 and p1.radius) or 40
	local reduced = st.quality == "Reduced"
	st.floorY = center.Y
	local tStop = partAt(st, 1)
	local tBurst = partAt(st, 3)
	if tBurst <= tStop then
		tBurst = st.contactAt + 3.0
	end
	local tLand = tBurst - 0.4
	-- the three lines, from the wall parts' placed footprints (law 10: the wall stands on its lane's centreline)
	local lines = {}
	for i = 3, 5 do
		local lp = parts[i]
		if lp and typeof(lp.origin) == "Vector3" and typeof(lp.direction) == "Vector3" then
			local a = lp.origin
			local b = lp.origin + unitFlat(lp.direction) * (lp.length or 42)
			table.insert(lines, { a = a, b = b, width = lp.width or 14 })
		end
	end
	if #lines < 3 then
		lines = {}
		local function P(f, r)
			return center + dir * f + right * r
		end
		lines[1] = { a = P(16, -22), b = P(16, 22), width = 14 }
		lines[2] = { a = P(16, 22), b = P(-8.4, 56.8), width = 13.6 }
		lines[3] = { a = P(16, -22), b = P(-8.4, -56.8), width = 13.6 }
	end
	-- Draw order: the left line from its near end to the back corner, the back line, the right line out to its near end.
	-- Sort by which end is nearer the camera side (the caster's side, -dir).
	local function nearEnd(l)
		return if (l.a - center):Dot(dir) < (l.b - center):Dot(dir) then l.a else l.b
	end
	local back, left, rightLine
	for _, l in lines do
		local mid = (l.a + l.b) * 0.5
		local side = (mid - center):Dot(right)
		if math.abs(side) < 8 then
			back = l
		elseif side < 0 then
			left = l
		else
			rightLine = l
		end
	end
	back = back or lines[1]
	left = left or lines[3]
	rightLine = rightLine or lines[2]
	local leftNear = nearEnd(left)
	local leftFar = if leftNear == left.a then left.b else left.a
	local rightNear = nearEnd(rightLine)
	local rightFar = if rightNear == rightLine.a then rightLine.b else rightLine.a
	local backL = if (back.a - center):Dot(right) < 0 then back.a else back.b
	local backR = if backL == back.a then back.b else back.a
	local route = {
		{ from = leftNear, to = leftFar, t0 = st.contactAt + 0.1, t1 = st.contactAt + 0.9, line = left },
		{ from = backL, to = backR, t0 = st.contactAt + 0.95, t1 = st.contactAt + 1.75, line = back },
		{ from = rightFar, to = rightNear, t0 = st.contactAt + 1.8, t1 = st.contactAt + 2.55, line = rightLine },
	}
	local casterSide = (st.origin or (center - dir * 56))
	local landAt = rightNear + (casterSide - rightNear).Unit * 7
	landAt = Vector3.new(landAt.X, center.Y, landAt.Z)

	-- ── the field (one per client)
	local field, owner = startCalm(st, center)
	local floorSheet, debris, frostEdge = nil, {}, nil
	if owner then
		floorSheet = own(st, "Cylinder", STEEL_DEEP, Enum.Material.SmoothPlastic, Vector3.new(0.2, 2, 2))
		frostEdge = mesh(st, "ShockDisc", { material = Enum.Material.Neon, color = SNOW, outline = false, size = Vector3.new(4, 0.3, 4) })
		local nDebris = if reduced then 6 else 14
		for i = 1, nDebris do
			local a = hash(i * 5.3) * 2 * math.pi
			local r = radius * (0.15 + 0.8 * hash(i * 2.7))
			local tone = i % 3
			debris[i] = {
				part = own(st, "Block", if tone == 0 then SLATE_LIFT elseif tone == 1 then STEEL_DEEP else PALE, Enum.Material.Slate,
					Vector3.new(0.6 + 1.2 * hash(i * 1.3), 0.5 + 0.9 * hash(i * 4.9), 0.6 + 1.1 * hash(i * 8.1)), if tone == 2 then "shard" else "boulder"),
				pos = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r),
				hang = 1.5 + 7.5 * hash(i * 6.6),
				spin = Vector3.new(hash(i) * 6, hash(i * 2) * 6, hash(i * 3) * 6),
				seed = hash(i * 3.9),
			}
		end
	end

	-- ── the cyan lines (drawn by the passes) and the walls (burst at part 3)
	local cyanLines = {}
	for i = 1, #route do
		cyanLines[i] = {
			glow = own(st, "Block", CYAN, Enum.Material.Neon, Vector3.new(0.6, 0.14, 1)),
			core = own(st, "Block", CYAN_HOT, Enum.Material.Neon, Vector3.new(0.22, 0.18, 1)),
		}
	end
	local camProxy = casterSide - dir * 24 + UP * 11.5
	local WALL_H = 50
	local LEAN = 10
	local walls = {}
	for i, leg in route do
		local l = leg.line
		local len = (l.b - l.a).Magnitude
		local along = unitFlat(l.b - l.a)
		local normal = rightOf(along)
		local mid = (l.a + l.b) * 0.5
		if normal:Dot(mid - camProxy) < 0 then
			normal = -normal -- the wall's back faces away from the camera; it leans that way
		end
		local n = if reduced then (if i == 2 then 5 else 4) else (if i == 2 then 9 else 7)
		local slabs = {}
		for s = 1, n do
			local seed = hash(i * 17 + s * 3.1)
			local tall = WALL_H * (if s == math.ceil(n / 2) then 1 else 0.8 + 0.2 * seed)
			local tone = (s + i) % 2
			slabs[s] = {
				k = (s - 0.5) / n, seed = seed, tall = tall, width = len / n * 1.1,
				body = own(st, "Block", if tone == 0 then WALL_A else WALL_B, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 4.6), "menhir"),
				rim = own(st, "Block", SNOW, Enum.Material.Snow, Vector3.new(1, 0.9, 5), "boulder"),
				crest = if not reduced and i == 2 and s % 2 == 1 then mesh(st, "Shard", { material = Enum.Material.Neon, color = CORE, outline = false, size = Vector3.new(1.4, 6, 1.6) }) else nil,
			}
		end
		walls[i] = { a = l.a, along = along, normal = normal, len = len, slabs = slabs, width = l.width,
			core = own(st, "Block", SLATE, Enum.Material.SmoothPlastic, Vector3.new(1, 1, 1), "pane"),
			base = own(st, "Block", CORE, Enum.Material.Neon, Vector3.new(1, 1.4, 0.6), "beam") }
	end

	local companion = companionModel(st.userId)
	local ghost = if companion then nil else ghostHarrier(st)
	st.qRoute, st.qLand, st.qBurst = route, landAt, tBurst

	-- harrier position on the route at t (nil before the first pass and after landing)
	local function harrierAt(t)
		for _, leg in route do
			if t >= leg.t0 and t <= leg.t1 then
				local k = smooth(window(t, leg.t0, leg.t1)) * 0.7 + window(t, leg.t0, leg.t1) * 0.3
				local p = leg.from:Lerp(leg.to, k)
				return p, unitFlat(leg.to - leg.from, dir)
			end
		end
		-- turns between passes: a short arc from one leg's end to the next leg's start
		for i = 1, #route - 1 do
			local a, b = route[i], route[i + 1]
			if t > a.t1 and t < b.t0 then
				local k = smooth(window(t, a.t1, b.t0))
				return a.to:Lerp(b.from, k), unitFlat(b.to - b.from, dir)
			end
		end
		return nil
	end
	st.harrierAt = harrierAt

	local sky, motes = {}, {}
	local released, stopped, burstDone, restopped = false, false, false, false
	local lastTrace = 0
	addLayer(st, function(t)
		-- ── phase 1: the wind stops
		if owner and t >= st.windupAt + 0.05 and #sky == 0 then
			-- the slate sky bank closing behind the back line (world space: billboards planted beyond the field)
			local nBank = if reduced then 2 else 5
			for i = 1, nBank do
				local k = (i - 0.5) / nBank - 0.5
				local pos = center + dir * (radius + 6 + 10 * hash(i * 3.3)) + right * k * radius * 2.2 + UP * (26 + 10 * hash(i * 7.1))
				local h = sburst(st, "StillAir", { at = cameraFacing(pos), size = 78, loopFor = math.max(0.3, st.tailUntil - t), color = TINT_STEEL,
					brightness = 0.8, passes = if reduced then { "dark" } else { "dark", "emissive" } })
				sky[#sky + 1] = h or false
			end
			-- frost motes hanging over the field
			for i = 1, if reduced then 1 else 3 do
				local a = (i - 1) / 3 * 2 * math.pi
				local pos = center + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.45 + UP * 8
				motes[#motes + 1] = sburst(st, "StillAir", { at = cameraFacing(pos), size = 52, loopFor = math.max(0.3, tBurst - t), color = TINT_STEEL,
					passes = if reduced then { "emissive" } else { "core", "emissive" } }) or false
			end
			cue("WindStops", st, center)
		end
		if t >= st.releaseAt - 0.02 and not released then
			released = true
			sourceFlare(st, 9)
			cue("DeadCalm", st, center)
		end
		if t >= tStop - 0.01 and not stopped then
			stopped = true
			cue("FieldStops", st, center)
			for k = 1, if reduced then 1 else 4 do
				local a = (k - 1) / 4 * 2 * math.pi + 0.4
				local at = if k == 1 then center else center + (dir * math.cos(a) + right * math.sin(a)) * radius * 0.55
				sburst(st, "StillFrost", { at = cameraFacing(at), size = 56, lifetime = 1.0 })
			end
		end
		if t >= partAt(st, 2) - 0.01 and not restopped then
			restopped = true
			sburst(st, "StillFrost", { at = cameraFacing(center + UP * 2), size = 60, lifetime = 1.0 })
		end
		-- the frost sheet spreads from the target over the wind-up and part 1's sweep, then fades in the tail
		local spreadK = easeOut(window(t, st.windupAt + 0.1, tStop + 0.5), 1.6)
		local sheetFade = window(t, tBurst + 0.05, tBurst + 0.6)
		local sr = radius * 1.04 * spreadK
		if floorSheet then
			if sr < 0.5 then
				floorSheet.Transparency = 1
			else
				placeDisc(floorSheet, center + UP * 0.06, sr, 0.16)
				floorSheet.Transparency = math.clamp(0.55 + 0.45 * sheetFade, 0, 1)
			end
		end
		if frostEdge then
			if sr < 0.5 then
				frostEdge:SetTransparency(1)
			else
				frostEdge:SetSize(Vector3.new(2 * sr * 1.01, 0.3, 2 * sr * 1.01))
				frostEdge:PivotTo(CFrame.new(center + UP * 0.03))
				frostEdge:SetTransparency(math.clamp(0.86 + 0.14 * sheetFade, 0, 1))
			end
		end
		stamp(st, "fade", sr * (1 - sheetFade))
		-- hanging debris: lifts off the floor in the wind-up and stops dead; drops when motion returns
		local hangN = 0
		for _, d in debris do
			local p = d.part
			if not p then
				continue
			end
			local t0 = st.windupAt + 0.15 + 0.5 * d.seed
			local up = easeOut(window(t, t0, t0 + 0.35), 3)
			local y = d.hang * up
			local spinK = clamp01((t - t0) / 0.35) * (1 - up) -- turning while it rises, still once it hangs
			local cf = CFrame.new(d.pos + UP * (0.3 + y)) * CFrame.Angles(d.spin.X * (0.3 + spinK), d.spin.Y * (0.3 + spinK), d.spin.Z * 0.3)
			if t >= tBurst then
				local dt = t - tBurst
				local fall = 0.5 * 180 * dt * dt
				cf = CFrame.new(d.pos + UP * math.max(0.3, 0.3 + y - fall)) * CFrame.Angles(d.spin.X + dt * 4, d.spin.Y, d.spin.Z + dt * 3)
			end
			p.CFrame = cf
			p.Transparency = if up <= 0.01 then 1 else math.clamp(window(t, tBurst + 0.6, st.tailUntil), 0, 1)
			if up > 0.5 and t < tBurst then
				hangN += 1
			end
		end
		stamp(st, "debris", hangN)
		-- ── phase 2: the passes draw the cyan lines
		local drawn = 0
		for i, leg in route do
			local c = cyanLines[i]
			local k = window(t, leg.t0, leg.t1)
			k = smooth(k) * 0.7 + k * 0.3
			local burstFlash = envelope0(t, tBurst - 0.03, tBurst + 0.25)
			local gone = window(t, tBurst + 0.2, tBurst + 0.6)
			local len = (leg.to - leg.from).Magnitude * k
			local shown = len > 0.3 and gone < 0.99
			local mid = leg.from + (leg.to - leg.from).Unit * len * 0.5
			local along = unitFlat(leg.to - leg.from, dir)
			if c.glow then
				c.glow.Size = Vector3.new(0.6 + 0.8 * burstFlash, 0.14, math.max(0.3, len))
				c.glow.CFrame = CFrame.lookAlong(mid + UP * 0.12, along)
				c.glow.Color = CYAN:Lerp(CORE, burstFlash)
				c.glow.Transparency = if shown then math.clamp(0.05 + gone, 0, 1) else 1
			end
			if c.core then
				c.core.Size = Vector3.new(0.22, 0.18, math.max(0.3, len))
				c.core.CFrame = CFrame.lookAlong(mid + UP * 0.16, along)
				c.core.Transparency = if shown then math.clamp(gone, 0, 1) else 1
			end
			if shown then
				drawn += len
			end
		end
		stamp(st, "lines", drawn)
		-- the pen tip: a cyan trace under the harrier every 0.12 s while it draws
		local hp, hdir = harrierAt(t)
		if hp and t - lastTrace >= (if reduced then 0.3 else 0.12) then
			for _, leg in route do
				if t >= leg.t0 and t <= leg.t1 then
					lastTrace = t
					sburst(st, "CyanTrace", { at = cameraFacing(Vector3.new(hp.X, center.Y + 0.6, hp.Z)), size = 12, lifetime = 0.7 })
					break
				end
			end
		end
		-- the stand-in harrier flies the route when the owner's Stillwind is not out
		if ghost then
			local cf
			local folded = false
			if hp then
				cf = CFrame.lookAlong(Vector3.new(hp.X, center.Y + 5, hp.Z), hdir)
			elseif t > route[3].t1 and t < st.tailUntil - 0.6 then
				local k = smooth(window(t, route[3].t1, tLand))
				cf = CFrame.lookAlong(route[3].to:Lerp(landAt, k) + UP * (5 * (1 - k) + 0.2), unitFlat(landAt - route[3].to, dir))
				folded = t >= tLand
			end
			if cf then
				placeGhost(ghost, cf, if folded then 0 else 14 * math.sin(t * 2 * math.pi * 0.9), folded, 0.05)
			else
				placeGhost(ghost, CFrame.identity, 0, false, 1)
			end
		end
		-- ── phase 3: motion returns, the lines burst into walls of ice 50 tall
		if t >= tBurst - 0.01 and not burstDone then
			burstDone = true
			cue("WallsBurst", st, center)
			for _, h in motes do
				if h then
					stopFlip(h)
				end
			end
			local cam = Workspace.CurrentCamera
			local camPos = if cam then cam.CFrame.Position else camProxy
			for i, w in walls do
				local spots = if reduced then 1 else (if i == 2 then 4 else 3)
				for s = 1, spots do
					local at = w.a + w.along * w.len * ((s - 0.5) / spots)
					if (at - camPos).Magnitude > 45 then -- no white burst right in front of the lens
						sburst(st, "IceDrop", { at = cameraFacing(at), size = 70, lifetime = 1.2, color = TINT_STEEL })
					end
				end
			end
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.2), size = radius * 1.6, lifetime = 0.7, color = TINT_STEEL })
		end
		local wallUp = easeOut(window(t, tBurst - 0.02, tBurst + 0.18), 2.6)
		local overshoot = 1 + 0.06 * math.sin(math.pi * window(t, tBurst + 0.1, tBurst + 0.4))
		local crack = envelope0(t, tBurst + 0.85, tBurst + 1.05)
		local sink = smooth(window(t, tBurst + 1.0, st.tailUntil - 0.05))
		local tallest = 0
		for _, w in walls do
			for _, s in w.slabs do
				local b, rim = s.body, s.rim
				local h = s.tall * wallUp * overshoot * (1 - 0.92 * sink)
				local base = w.a + w.along * w.len * s.k
				local face = CFrame.lookAlong(base, w.normal) * rot(-LEAN, 0, 0)
				local shown = h > 0.4
				if b then
					b.Size = Vector3.new(s.width, math.max(0.4, h), 4.6)
					b.CFrame = face * CFrame.new(0, h * 0.5 - 0.3 - 2 * sink, 0)
					b.Transparency = if shown then math.clamp(0.02 + sink * 0.6, 0, 1) else 1
				end
				if rim then
					rim.Size = Vector3.new(s.width * 1.03, 0.9 + 1.2 * crack, 5)
					rim.CFrame = face * CFrame.new(0, h - 0.3 - 2 * sink, 0)
					rim.Transparency = if shown then math.clamp(0.02 + sink * 0.8, 0, 1) else 1
				end
				if s.crest then
					if shown and sink < 0.6 then
						s.crest:SetSize(Vector3.new(1.4, 6 * wallUp, 1.6))
						s.crest:PivotTo(face * CFrame.new((s.seed - 0.5) * s.width * 0.5, h - 0.3 - 2 * sink + 2.6, 0) * rot(0, 0, (s.seed - 0.5) * 30))
						s.crest:SetTransparency(math.clamp(0.05 + sink * 1.5, 0, 1))
					else
						s.crest:SetTransparency(1)
					end
				end
				if shown then
					tallest = math.max(tallest, h * math.cos(rad(LEAN)))
				end
			end
		end
		stamp(st, "walls", tallest)
		-- each wall: a white-hot burst line along its camera-side base and a storm-slate fracture band across its face
		for _, w in walls do
			local h = WALL_H * wallUp * (1 - 0.92 * sink)
			local midBase = w.a + w.along * w.len * 0.5
			local face = CFrame.lookAlong(midBase, w.normal) * rot(-LEAN, 0, 0)
			if w.base then
				w.base.Size = Vector3.new(w.len, 1.4 + 1.2 * envelope0(t, tBurst - 0.02, tBurst + 0.5), 0.6)
				w.base.CFrame = face * CFrame.new(0, 0.7 - 2 * sink, 2.6)
				w.base.Transparency = if h > 0.4 then math.clamp(0.02 + sink, 0, 1) else 1
			end
			if w.core then
				w.core.Size = Vector3.new(w.len * 0.99, math.max(0.3, h * 0.07), 0.5)
				w.core.CFrame = face * CFrame.new(0, h * 0.16 - 2 * sink, 2.45)
				w.core.Transparency = if h > 0.4 then math.clamp(0.05 + sink, 0, 1) else 1
			end
		end
		if crack > 0.5 and not st.cracked then
			st.cracked = true
			cue("WallsCrack", st, center)
			if not reduced then
				local w = walls[2]
				if w then
					local at = w.a + w.along * w.len * 0.5 + UP * 12
					burst(st, "Energy", "Starburst", { at = cameraFacing(at), size = 20, lifetime = 0.3, color = TINT, brightness = 1.2 })
				end
			end
		end
		if t > st.tailUntil + 0.02 and field and field.st == st then
			field.done = true
			if calm == field then
				calm = nil
			end
		end
		return t < st.tailUntil + 0.05
	end)
	st.performAlways = true
	st.perform = function(t, motion, model)
		local hp, hdir = harrierAt(t)
		local takeoff = smooth(window(t, st.windupAt, st.contactAt + 0.1))
		local home = smooth(window(t, tBurst + 0.2, tBurst + 1.2))
		local goal
		local folded = 0
		if hp then
			goal = CFrame.lookAlong(Vector3.new(hp.X, center.Y + 5 + 0.5 * math.sin(t * 2), hp.Z), hdir)
		elseif t < route[1].t0 then
			-- phase 1: it rises and hangs over its first line's near end, wings spread, the only thing moving
			goal = CFrame.lookAlong(route[1].from + UP * 6, unitFlat(route[1].to - route[1].from, dir))
		else
			local k = smooth(window(t, route[3].t1, tLand))
			local p = route[3].to:Lerp(landAt, k) + UP * (5 * (1 - k))
			goal = CFrame.lookAlong(p, unitFlat(casterSide - landAt, dir))
			folded = window(t, tLand, tLand + 0.3)
		end
		local w = takeoff * (1 - home)
		flyTo(motion, model, goal, w)
		local gliding = w * (1 - folded)
		spread(motion, 6, 4, gliding)
		flap(motion, t, 22, gliding, 0.9)
		pose(motion, "head", rot(-14, 0, 0), gliding)
		pose(motion, "tail", rot(-10, 0, 0), gliding)
		legsTuck(motion, gliding)
		-- landed: wings fold along the back, head up, tail down
		fold(motion, folded * (1 - home))
		pose(motion, "head", rot(12, 0, 0), folded * (1 - home))
		pose(motion, "tail", rot(10, 0, 0), folded * (1 - home))
	end
end

-- ── Stillness overlay: frost steps on enemies, the stop shell, the triple shattering it ──────────────────────────
local ENEMY_TAG = "BatEnemy"
local enemyById = {}
local frosted = {} -- enemyId -> { model, stage, stageUntil, stopUntil, parts = { ring, crust, shell, rim }, born }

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

local function frostParts(g)
	if g.parts then
		return g.parts
	end
	local function part(shape, color, material, kit)
		if kit then
			local q = if player and player:GetAttribute("ReducedEffects") == true then "Reduced" else "Full"
			local k = kitOwn("L03#frost#" .. tostring(g), q, kit, color, material)
			if k then
				return k
			end
		end
		local p = newOwn(shape)
		p.Color, p.Material, p.Reflectance, p.Transparency = color, material, 0, 1
		return p
	end
	g.parts = {
		ring = part("Cylinder", SNOW, Enum.Material.Snow),
		crust = part("Block", PALE, Enum.Material.Ice, "boulder"),
		shell = part("Block", STEEL, Enum.Material.Ice, "boulder"),
		rim = part("Block", CORE, Enum.Material.Neon, "plate"),
		seam = part("Block", CYAN, Enum.Material.Neon, "pane"),
	}
	return g.parts
end

local function dropFrost(id)
	local g = frosted[id]
	if not g then
		return
	end
	frosted[id] = nil
	for _, p in g.parts or {} do
		law11Own[p] = nil
		releaseOwn(p)
	end
end

local function shatter(id, quality)
	local g = frosted[id]
	local model = (g and g.model) or enemyModel(id)
	local at = nil
	if model and model.Parent then
		local ok, cf, size = pcall(model.GetBoundingBox, model)
		if ok then
			at = cf.Position - UP * size.Y * 0.3
		end
	end
	stats.shatters += 1
	if at then
		local ctx = { castId = "L03#shatter", quality = quality or "Full", meshes = {}, own = {}, ownCount = 0, flips = {} }
		sburst(ctx, "IceDrop", { at = cameraFacing(at), size = 40, lifetime = 1.0, color = TINT_STEEL })
		burst(ctx, "Energy", "MuzzleFlare", { at = cameraFacing(at + UP * 2), size = 6, lifetime = 0.25, color = TINT })
		cue("StopShatters", nil, at)
	end
	if g then
		g.stage = 0
		g.stopUntil = 0
		g.stageUntil = 0
	end
end

local function onStillTarget(target, now)
	local id = target.stageOf
	if id == nil then
		return
	end
	if target.stripped then
		dropFrost(id)
		return
	end
	local stage = tonumber(target.stage) or 0
	if stage <= 0 then
		dropFrost(id)
		return
	end
	local g = frosted[id]
	if not g then
		g = { born = now }
		frosted[id] = g
	end
	g.model = g.model or enemyModel(id)
	g.need = tonumber(target.need) or 3
	local wasStopped = (g.stopUntil or 0) > now
	g.stage = stage
	g.stageUntil = now + 5
	if target.statue then
		g.stopUntil = now + 4
		g.stopAt = now
		if not wasStopped then
			stats.stops += 1
		end
	elseif wasStopped then
		g.stopUntil = 0
	end
	stats.steps += 1
end

local function stepFrost(now)
	for id, g in frosted do
		local model = g.model
		if not model or not model.Parent or (g.stageUntil or 0) < now then
			dropFrost(id)
			continue
		end
		local ok, cf, size = pcall(model.GetBoundingBox, model)
		if not ok then
			dropFrost(id)
			continue
		end
		local parts = frostParts(g)
		local floorY = cf.Position.Y - size.Y * 0.5
		local stopped = (g.stopUntil or 0) > now
		local born = clamp01((now - (g.stopAt or g.born or now)) / 0.12)
		local body = CFrame.new(cf.Position) * (cf - cf.Position)
		local foot = Vector3.new(cf.Position.X, floorY, cf.Position.Z)
		local r = math.max(size.X, size.Z) * 0.5 + 0.15
		-- step 1: a frost ring at the feet; step 2: frost crusted up to the waist
		placeDisc(parts.ring, foot + UP * 0.08, r, 0.16)
		parts.ring.Transparency = if stopped then 0.15 else 0.25
		local crustH = size.Y * (if stopped then 0 elseif (g.stage or 0) >= 2 then 0.5 else 0.18)
		parts.crust.Size = Vector3.new(size.X * 1.05, math.max(0.2, crustH), size.Z * 1.05)
		parts.crust.CFrame = body * CFrame.new(0, -size.Y * 0.5 + crustH * 0.5, 0)
		parts.crust.Transparency = if stopped or crustH < 0.3 then 1 else 0.3
		-- stopped: a faceted glacier ice shell, turned a few degrees, with a white rim and a thin cyan seam
		local shellH = size.Y * 1.06 * born
		parts.shell.Size = Vector3.new(size.X * 1.12, math.max(0.2, shellH), size.Z * 1.12)
		parts.shell.CFrame = body * CFrame.new(0, -size.Y * 0.5 + shellH * 0.5, 0) * CFrame.Angles(0, rad(8), rad(3))
		parts.shell.Transparency = if stopped then 0.2 else 1
		parts.rim.Size = Vector3.new(size.X * 1.16, 0.32, size.Z * 1.16)
		parts.rim.CFrame = body * CFrame.new(0, -size.Y * 0.5 + shellH, 0) * CFrame.Angles(0, rad(8), 0)
		parts.rim.Transparency = if stopped then 0.05 else 1
		parts.seam.Size = Vector3.new(0.18, math.max(0.2, shellH * 0.8), size.Z * 1.14)
		parts.seam.CFrame = body * CFrame.new(size.X * 0.18, -size.Y * 0.5 + shellH * 0.45, 0) * CFrame.Angles(0, rad(8), rad(14))
		parts.seam.Transparency = if stopped then 0.1 else 1
		for _, p in parts do
			law11Part(p, floorY)
		end
	end
end

-- ── Idle body trails (Tier 5): frost motes off the wing tips of every Stillwind between casts ─────────────────────
local idleNext = setmetatable({}, { __mode = "k" })
local function stepIdle(now, busy)
	local folder = Workspace:FindFirstChild("EchowingCompanions")
	local camera = Workspace.CurrentCamera
	if not folder or not camera or not Flip then
		return
	end
	if player and player:GetAttribute("ReducedEffects") == true then
		return
	end
	for _, model in folder:GetChildren() do
		if not model:IsA("Model") or model:GetAttribute("SpeciesId") ~= KIT_ID or busy[model] then
			continue
		end
		if (idleNext[model] or 0) > now then
			continue
		end
		idleNext[model] = now + 0.32
		local pp = model.PrimaryPart
		if not pp or (pp.Position - camera.CFrame.Position).Magnitude > 90 then
			continue
		end
		local ctx = { castId = "L03#idle#" .. tostring(model:GetAttribute("OwnerUserId")), quality = "Full" }
		for _, name in { "CastOriginL", "CastOriginR" } do
			local a = findAttachment(model, name)
			if a then
				sburst(ctx, "CyanTrace", { at = cameraFacing(a.WorldPosition), size = 4.5, lifetime = 0.7, brightness = 0.8 })
				stats.idleTrails += 1
			end
		end
	end
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L03.Recent = recent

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
			warn("[L03] " .. tostring(err))
		end
	end
end

-- Hit results: a weakPoint hit is the triple landing on a stopped enemy (markBonus consumed its Mark). CastPulse carries
-- a damaging moment's results and CastResolved all of them, so a result is counted once per (enemy, damage) key.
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
			shatter(r.enemyId, st.quality)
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
				if type(target) == "table" and target.phase == "stage" and target.key == HOOK_KEY then
					onStillTarget(target, now)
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
		for id in frosted do
			dropFrost(id)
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
		if st.perform and (st.kind == "pet" or st.performAlways) then
			local model = st.model
			if not model or not model.Parent then
				model = companionModel(st.userId)
			end
			if st.kind == "pet" then
				st.model = model
			end
			if model and model.PrimaryPart then
				local motion = petMotions[model] or {}
				petMotions[model] = motion
				local ok, err = pcall(st.perform, t, motion, model)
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
		L03.Stats.poseMicros += us
		L03.Stats.poseFrames += 1
		L03.Stats.poseMaxMicros = math.max(L03.Stats.poseMaxMicros, us)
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
	if not L03.frozen then
		local ok, err = pcall(stepFrost, now)
		if not ok then
			noteError(err)
		end
		local busy = {}
		for model in petMotions do
			busy[model] = true
		end
		ok, err = pcall(stepIdle, now, busy)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L03.Start()
	if started then
		return
	end
	started = true
	L03.connections = {}
	RunService:BindToRenderStep("L03SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L03.stopped then
			return
		end
		L03.connections[#L03.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "MuzzleFlare" }, { "Energy", "SparkShower" }, { "Energy", "Starburst" }, { "Energy", "RingPulse" },
			{ "Energy", "EnergyMotes" }, { "Impact", "ShockRingGround" }, { "Impact", "SmokeLinger" }, { "Impact", "RubbleSpray" } }
		if Species then
			for _, effect in { "StillFrost", "IceDrop", "SquallSnow", "HeatShimmer", "CyanTrace", "StillAir" } do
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

function L03.Debug()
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
	local nFrost = 0
	for _ in frosted do
		nFrost += 1
	end
	return { stats = stats, pose = L03.Stats, live = live, frosted = nFrost, calm = calm ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L03 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L03.WaitFreeze(slot, field, offset, kind, timeout)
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
		L03.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L03.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L03.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L03.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L03.Thaw()
	L03.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, frost) and require a fresh clone.
function L03.Stop()
	L03.stopped = true
	RunService:UnbindFromRenderStep("L03SpeciesLayers")
	for _, c in L03.connections or {} do
		c:Disconnect()
	end
	for _, st in casts do
		finishState(st)
	end
	for id in frosted do
		dropFrost(id)
	end
	calm = nil
end

function L03.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L03.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L03StudioBridge")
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

function L03.LayerLog(castId)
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
function L03.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "IceDrop", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l03probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l03probe") }
end

-- Studio bench: re-pose cost of n L03 atlas bodies with a full cast pose (the re-pose is per L03 body only).
function L03.Bench(n, frames)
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
		for i, m in models do
			local motion = {}
			spread(motion, 18, 26, 1)
			flap(motion, f / 60, 14, 1, 1.4)
			pose(motion, "head", rot(-30, 0, 0), 1)
			pose(motion, "tail", rot(-22, 0, 0), 1)
			legsTuck(motion, 1)
			flyTo(motion, m, CFrame.new(40 + i * 14, 6 + math.sin(f / 20), 300), 1)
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

L03.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L03StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L03StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L03[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L03.Start()

return L03
