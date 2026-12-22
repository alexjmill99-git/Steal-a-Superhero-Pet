--!nonstrict
-- L11 Icewire species layers for the pet ability overhaul (Phase 4 batch 6, claude-ability-l11-1203).
--
-- Kit: Shared.Pets.AbilityKits.L11 (roster-4 "L11 Icewire": Technopath, white-necked puffbird, Tier 3, Rapid). This
-- module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the loop zap's
-- flat loops of signal (faceted cyan hoops with a static-white core that widen to 20 across, tear and colour-split
-- where they hit) and its upright finisher loop; the Icewire rail (an uplink from the crest to an ice relay knot 24
-- up, then a cyan rail down the lane with white data packets racing along it and grey-black scan bars on the floor);
-- Open channel's rabbit-ear antenna 16 tall with lock lines to every enemy and an antenna icon over each; Frequency
-- hop's colour-split afterimages firing spectrum walls (equaliser bars 18 tall) from three spots; and the Wideband
-- set piece (a black lattice broadcast tower 55 tall with frost-white edges at the field's far rim, pouring a signal
-- ring off its top every quarter second, each a wall 30 tall of grey-black static panes with a cyan leading edge
-- crossing the field, the picture breaking up more with every ring, two frames of static on the eighth, then clear).
-- Hook: abilityKit.hook.scramble (server op "scramble"): every enemy a hit reaches flickers with static (StaticHaze at
-- the hit), and Open channel's marked enemies are struck by cyan arcs on the caster's next move (CastPulse
-- scramble.arc). Plain parts come from a small own pool, the Niagara layers play through AbilityFlipbookPlayer (shared
-- Energy/Impact bakes plus the species bakes in Shared.Vfx.L11IcewireNiagara, registered as AbilityLibrary.Icewire),
-- and the pet performance re-poses the AtlasPetRig puffbird. The avatar's body belongs to the universal cast clip
-- (AvatarCastAnimator); L11 draws only hand-side signal there.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L11". It listens to EchowingNet.CastFX itself; the Cast Director loads it
-- from controllers/AbilitySpecies. Plumbing from batch 5's atlas template (S50/L08 lineage, K3 law 11 fix).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the crest/hand signal glow, the uplink and the R afterimages follow the caster every frame;
-- released loops, the rail, the antenna, the spectrum walls, the tower and its rings stay at their server positions;
-- antenna icons follow their enemies until the Mark is consumed or expires.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L11.Debug(), L11.WaitFreeze(...), L11.FreezeAt(...), L11.Thaw(), L11.LayerLog(), L11.Bench(n, frames),
-- L11.Stats (poseMicros / poseFrames / poseMaxMicros).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L11 = {}

local KIT_ID = "L11"
local LIB = "Icewire" -- species Niagara library (L11IcewireNiagara, registered at module start)
local player = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local UP = Vector3.yAxis
local rad = math.rad
local PARK = CFrame.new(0, -4096, 0)

-- ── Species data (batch 6 template: palette, tints, Niagara systems and the channel map are in the head part) ──
-- Kit palette: core static white, saturated signal cyan (reads on the floor, J8), dark TV-static grey-black, complement
-- signal blue. Tier 3 third accent: the red of the red/blue colour split. FROST is the frost-white edge of the ice and
-- lattice (SmoothPlastic: white is an edge, never the hero); EDGE the Neon cyan leading edge of every signal shape.
local WHITE = Color3.fromRGB(236, 248, 255) -- kit core: static white (cores only)
local CYAN = Color3.fromRGB(0, 168, 205) -- kit saturated: signal cyan
local STATIC = Color3.fromRGB(34, 40, 50) -- kit dark: TV-static grey-black (alpha blended panes, haze, floor)
local BLUE = Color3.fromRGB(60, 92, 255) -- kit complement: signal blue (colour-split fringe)
local RED = Color3.fromRGB(255, 54, 86) -- third accent: the red colour-split fringe
local EDGE = Color3.fromRGB(40, 226, 255) -- Neon leading edge of loops, rails, rings and bars
local FROST = Color3.fromRGB(214, 236, 248) -- frost-white edges (ice, lattice braces)
local IRON = Color3.fromRGB(22, 26, 32) -- the tower's black lattice (a palette-dark iron, not pure black)
local FLOOR = Color3.fromRGB(24, 30, 38) -- floor static: scan bars, tiles, disc edges (dark, never a bright disc)
local FLAME = CYAN -- own()'s default part colour (the kit's saturated role)
local TINT = { emissive = CYAN, core = WHITE, dark = STATIC }
local TINT_EDGE = { emissive = EDGE, core = WHITE, dark = STATIC }
local TINT_RED = { emissive = RED, core = WHITE, dark = STATIC }
local TINT_BLUE = { emissive = BLUE, core = WHITE, dark = STATIC }
local TINT_STATIC = { emissive = Color3.fromRGB(150, 165, 178), core = WHITE, dark = STATIC }
local TINT_FLOOR = { emissive = Color3.fromRGB(0, 66, 86), core = Color3.fromRGB(44, 58, 66), dark = STATIC } -- floor-safe (J8)
local SPECIES_EFFECTS = { "SignalZap", "DataBurst", "StaticHaze", "StaticBurst", "TowerBroadcast" } -- L11 take t01
-- own()'s default part colour is FLAME (= CYAN, the kit's saturated role), set above.
-- ── Cast performance: the AtlasPetRig puffbird ─────────────────────────────────────────────────────────────────
-- Same axes as the template: -Z forward, +X right; positive pitch raises the front of a group (the bill tips up),
-- positive yaw turns it left, positive roll lifts its right side. motion.root re-poses the whole body about rootPivot.
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", crest = "Crest", tail = "Tail",
	wingL = "WingL", wingR = "WingR", legL = "LegL", legR = "LegR",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L11.CHANNEL = CHANNEL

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
local Line = optional(controllers, "AbilitySoftLine") -- soft-hero retrofit G04 (9 Dec)
local Orb = optional(controllers, "AbilitySoftOrb")
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local MeshKit = optional(Vfx, "MeshKit")
local Species = nil -- the species bakes (L11IcewireNiagara), registered as AbilityLibrary.Icewire
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L11IcewireNiagara")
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
L11.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L11/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L11.SetAudioHook(fn)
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

-- A species bake from the species library (L11IcewireNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L11BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L11Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L11Fx"
		fxFolder.Parent = Workspace
	end
	return fxFolder
end

local ownFree = { Block = {}, Cylinder = {}, Ball = {} }
local OWN_CAP = { Full = 100, Reduced = 45 }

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
	p:SetAttribute("L11Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local Stand = {} -- kit stand-ins (soft-hero retrofit G04), defined below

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
	local list = ownFree[p:GetAttribute("L11Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end


-- ── Kit stand-ins (soft-hero retrofit G04, 9 Dec; L03's G05 stand-in) ───────────────────────────────────────────
-- own(..., kit) returns a stand-in with the Part fields the moves write (Size, CFrame, Transparency, Color, Material)
-- and read (Position), forwarded to a soft helper or a pooled kit mesh fitted to the same box. No call site's motion
-- changes, and the law 11 pass reads and fades it like a part. Without the helper or the pool it is the old Part.
--   line    a straight light line (AbilitySoftLine body on Energy/BeamStrip) down the box's longest axis
--   lineZ   the same down the box's Z (hoop chords: Z is the chord even while the hoop is small)
--   orb     a Ball as a Neon SphereShell orb with its glow sheet; bead: the same without the glow (white cores)
--   beam    Neon BeamCylinder along the long axis, a third wider (glowing rods)
--   rod     the same in the part's own material (iron and frost antenna rods)
--   shell   SphereShell fitted to the box (the antenna hub)
--   boulder BoulderAngular fitted to the box (ice knots)
--   plate   RimDisc for a flat Block (its Y the thickness: tower platforms)
--   truss   Truss down the box's longest axis (the tower mast)
local KIT_MESH = { beam = "BeamCylinder", rod = "BeamCylinder", shell = "SphereShell", boulder = "BoulderAngular", plate = "RimDisc",
	truss = "Truss" }
local KIT_FIELDS = { Size = true, CFrame = true, Transparency = true, Color = true, Material = true }
local LINE_SETTINGS = { bodyTaper = 1, overlap = 0.1, bodySolid = 0.9, bodyBrightness = 1.6 } -- L02 (G04) at 1.6: cyan, not white (r2)

local function lineSetOf(st)
	if st.lineSet == nil then
		st.lineSet = false
		if Line then
			local ok, set = pcall(Line.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, library = "Energy",
				strip = "BeamStrip", colour = TINT_EDGE, onError = function(e)
					stats.errors += 1
					stats.lastError = tostring(e)
				end, settings = LINE_SETTINGS })
			st.lineSet = ok and set or false
		end
	end
	return st.lineSet or nil
end

local function orbSetOf(st)
	if st.orbSet == nil then
		st.orbSet = false
		if Orb and Pool then
			local ok, set = pcall(Orb.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, colour = EDGE, core = WHITE,
				tint = TINT_EDGE, onError = function(e)
					stats.errors += 1
					stats.lastError = tostring(e)
				end })
			st.orbSet = ok and set or false
		end
	end
	return st.orbSet or nil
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

local function lineColour(c)
	return { emissive = c, core = c:Lerp(WHITE, 0.15) } -- the white middle comes from the hoop's own core lines
end

local function standApply(self)
	local d = rawget(self, "_d")
	local cf, size, t = d.CFrame, d.Size, d.Transparency
	local off = t >= 0.995 or cf == PARK
	if d.bolt then
		if off then
			Line.Hide(d.bolt)
			return
		end
		local mcf, msize = cf, size
		if d.kit == "lineZ" then
			mcf, msize = cf * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(size.X, size.Z, size.Y)
		else
			mcf, msize = longY(cf, size)
		end
		local half = msize.Y * (if d.kit == "lineZ" then 0.58 else 0.5) -- a Line's soft ends left gaps between hoop chords
		local w = math.max(msize.X, msize.Z)
		Line.Pose(d.bolt, (mcf * CFrame.new(0, -half, 0)).Position, (mcf * CFrame.new(0, half, 0)).Position,
			{ alpha = 1 - t, width = w * 1.3, body = w * 1.3, amp = 0 })
		return
	end
	if d.orb then
		if off then
			Orb.Hide(d.orb)
			return
		end
		Orb.Place(d.orb, cf.Position, math.max(size.X, size.Y, size.Z), 1 - t)
		return
	end
	local h = d.h
	if h.released then
		return
	end
	if off then
		h:SetTransparency(1)
		return
	end
	local name = KIT_MESH[d.kit]
	local mcf, msize = cf, size
	if d.kit == "beam" or d.kit == "rod" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.33
		msize = Vector3.new(w, msize.Y, w)
	elseif d.kit == "truss" then
		mcf, msize = longY(cf, size)
		local w = math.max(msize.X, msize.Z) * 1.7 -- a lattice needs more width than a solid shaft to read
		msize = Vector3.new(w, msize.Y, w)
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
	if k == "Color" then
		if d.orb then
			d.orb.body.Part.Color = v
		elseif d.h and not d.h.released then
			d.h.Part.Color = v
		end
		return
	elseif k == "Material" then
		return
	end
	standApply(self)
end

function Stand.Destroy(self)
	local d = rawget(self, "_d")
	if d.bolt then
		pcall(Line.Hide, d.bolt)
	elseif d.orb then
		pcall(Orb.Hide, d.orb)
	elseif d.h and not d.h.released then
		pcall(function()
			d.h:Release()
		end)
	end
end

-- A stand-in for cast `st`, nil when it cannot be made.
local function kitOwn(st, kit, color, material)
	local d = { kit = kit, Size = Vector3.one, CFrame = PARK, Transparency = 1, Color = color or FLAME, Material = material }
	if kit == "line" or kit == "lineZ" then
		local set = lineSetOf(st)
		if not set then
			return nil
		end
		local ok, bolt = pcall(Line.Bolt, set, { body = 1, bodyLegs = 1, colour = lineColour(d.Color) })
		if not ok or not bolt then
			return nil
		end
		d.bolt = bolt
	elseif kit == "orb" or kit == "bead" then
		local set = orbSetOf(st)
		if not set then
			return nil
		end
		local ok, orb = pcall(Orb.Add, set, { colour = d.Color, core = false, shell = 0, glow = if kit == "orb" then 3 else false })
		if not ok or not orb then
			stats.meshDenied += 1
			return nil
		end
		d.orb = orb
	else
		local name = KIT_MESH[kit]
		local entry = name and MeshKit and MeshKit.Get(name)
		if not (entry and Pool) then
			return nil
		end
		local ok, h = pcall(Pool.Acquire, name, { castId = st.castId, quality = st.quality, lifetime = 120, cframe = PARK, color = d.Color,
			material = if entry.kind == "energy" then Enum.Material.Neon else Enum.Material.SmoothPlastic, outline = false, transparency = 1 })
		if not ok or not h then
			stats.meshDenied += 1
			return nil
		end
		d.h = h
		h.Part.Material = if kit == "beam" then Enum.Material.Neon else (material or Enum.Material.SmoothPlastic)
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
		local k = kitOwn(st, kit, color, material)
		if k then
			k.Size = size or Vector3.one
			st.ownCount += 1
			table.insert(st.own, k)
			return k
		end
	end
	local p = newOwn(shape)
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
	-- L11 Studio (lead note 18:50, L14 fix): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
		-- L11 Studio (lead note 18:50, L14 fix): the long-axis ends too (a tilted spike reaches a warning with its tip)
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
-- (CHANNEL and L11.CHANNEL are in the head part.)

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

-- A whole-body turn (yaw, degrees, about the model's vertical through its pivot) or rear (pitch, degrees).
local function turnBody(motion, pitch, yaw, w)
	if w > 0.001 then
		motion.root = (motion.root or CFrame.identity) * CFrame.identity:Lerp(rot(pitch, yaw, 0), math.min(w, 1.5))
	end
end

-- The puffbird aims signal with its head: a tilt (roll, degrees; + lifts the right side) with the bill following and
-- the crest flicking the other way, the body counter-rolling a little.
local function headTilt(motion, roll, pitch, w)
	pose(motion, "head", rot(pitch, 0, roll), w)
	pose(motion, "jaw", rot(pitch * 0.4, 0, roll * 0.3), w)
	pose(motion, "crest", rot(-10, 0, -roll * 0.6), w)
	pose(motion, "spine", rot(0, 0, -roll * 0.18), w)
end

-- The crest raised as an antenna (pitch back), the head lifted. w = 0..1.
local function crestUp(motion, amount, w)
	pose(motion, "crest", rot(amount, 0, 0), w)
	pose(motion, "head", rot(amount * 0.35, 0, 0), w)
end

-- Wings opened out from the body (roll), swept forward (yaw) by `sweep`. w = 0..1.
local function wingsOpen(motion, open, sweep, w)
	pose(motion, "wingR", rot(0, -(sweep or 0), -open), w)
	pose(motion, "wingL", rot(0, sweep or 0, open), w)
end

-- The bench's full cast pose (L11.Bench calls spread(motion, reach, splay, w)): wings wide, crest up, bill open.
local function spread(motion, reach, splay, w)
	wingsOpen(motion, splay, reach * 0.3, w)
	crestUp(motion, 60, w)
	pose(motion, "jaw", rot(-reach, 0, 0), w)
end

-- Brace: the legs flex, the tail drops, the body sinks `dy` studs.
local function brace(motion, w, dy)
	pose(motion, "legL", rot(-22, 0, 0), w)
	pose(motion, "legR", rot(-22, 0, 0), w)
	pose(motion, "tail", rot(-18, 0, 0), w)
	lift(motion, -(dy or 0.5), w)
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
	if st.lineSet then
		pcall(Line.End, st.lineSet)
	end
	if st.orbSet then
		pcall(Orb.End, st.orbSet)
	end
	st.lineSet, st.orbSet = nil, nil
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
-- Interference (abilityKit.hook.scramble from the server op): { delay, lifetime, enemies, arcs? }. Read once at
-- acceptance. arcs = { at, part, ids, footprints } when Open channel's Marks were taken by this move.
local function scrambleOf(st)
	local hook = st.kit and st.kit.hook
	local s = type(hook) == "table" and hook.scramble or nil
	if type(s) ~= "table" then
		return nil
	end
	return s
end

-- Glitch amount at a time: a stepped jitter (re-rolled every 0.05 s) so tears read as scan-line breaks, not wobble.
local function glitch(t, seed)
	local step = math.floor(t / 0.05)
	return hash(step * 7.13 + seed * 3.7) * 2 - 1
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

-- The crest (the puffbird's antenna, where every signal starts): the Crest group's posed pivot on the atlas body, else
-- the CastOrigin socket; on a manual cast the avatar's hand (sourcePoint).
local function crestPoint(st)
	if st.kind == "pet" then
		local model = st.model or companionModel(st.userId)
		st.model = model
		local rig = model and rigOf(model)
		local g = rig and rig.byName[CHANNEL.crest]
		if g and g.pivot then
			return (g.pivot.CFrame * CFrame.new(0, 0.6, 0)).Position
		end
	end
	return sourcePoint(st)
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

local function zap(st, pos, size, life, tint)
	return sburst(st, "SignalZap", { at = cameraFacing(pos), size = size, lifetime = life or 0.5, color = tint or TINT })
end

-- The dark value layer: TV-static grey-black smoke with white noise specks (alpha blended dark pass + emissive specks).
local function staticHaze(st, pos, size, life, passes)
	return sburst(st, "StaticHaze", { at = cameraFacing(pos), size = size, lifetime = life or 1.4, passes = passes or { "dark" }, color = TINT_STATIC })
end

-- A faceted hoop of signal: `n` cyan Neon segments with a static-white inner line (and, at Full, red and blue
-- colour-split ghost arcs that only show while it tears). set(c, normal, r, alpha, tear, t, split):
-- c = centre, normal = the hoop plane's normal (unit), r = radius, tear 0..1 = scan-line jitter of the segments,
-- split = studs the red/blue ghosts sit off the hoop (0 hides them).
local function newHoop(st, n, opts)
	opts = opts or {}
	local reduced = st.quality == "Reduced"
	local hp = { body = {}, core = {}, red = {}, blue = {}, n = n, seed = opts.seed or 1 }
	for i = 1, n do
		hp.body[i] = own(st, "Block", opts.color or EDGE, NEON, Vector3.one, "lineZ")
		if not reduced or i % 2 == 0 then
			hp.core[i] = own(st, "Block", WHITE, NEON, Vector3.one, "lineZ")
		end
		if not reduced and opts.split ~= false and i % 2 == 1 then
			hp.red[i] = own(st, "Block", RED, NEON, Vector3.one, "lineZ")
			hp.blue[i] = own(st, "Block", BLUE, NEON, Vector3.one, "lineZ")
		end
	end
	local width = opts.width or 1.1
	function hp.set(c, normal, r, alpha, tear, t, split)
		if alpha <= 0.003 or r < 0.2 then
			for _, list in { hp.body, hp.core, hp.red, hp.blue } do
				for _, p in list do
					if p then
						p.Transparency = 1
					end
				end
			end
			return
		end
		local nrm = normal.Unit
		local u = nrm:Cross(UP)
		if u.Magnitude < 1e-3 then
			u = Vector3.xAxis
		end
		u = u.Unit
		local v = nrm:Cross(u).Unit
		local chord = 2 * r * math.sin(math.pi / n) * 1.06
		for i = 1, n do
			local a = (i - 0.5) / n * 2 * math.pi
			local radial = u * math.cos(a) + v * math.sin(a)
			local tangent = nrm:Cross(radial).Unit
			-- tear: a stepped sideways shove along u (scan-line break), different per segment
			local shove = u * (tear * 2.4 * glitch(t or 0, hp.seed * 31 + i)) + radial * (tear * 0.8 * glitch(t or 0, hp.seed * 17 + i * 3))
			local base = c + radial * r + shove
			local cf = CFrame.fromMatrix(base, radial, nrm, -tangent)
			local gap = tear > 0.05 and glitch(t or 0, hp.seed * 5 + i * 11) > 0.6 -- a dropped segment
			local b = hp.body[i]
			if b then
				b.Size = Vector3.new(width, width * 0.55, chord)
				b.CFrame = cf
				b.Transparency = if gap then 1 else 1 - alpha
			end
			local k = hp.core[i]
			if k then
				k.Size = Vector3.new(width * 0.4, width * 0.62, chord * 0.98)
				k.CFrame = cf * CFrame.new(-width * 0.2, 0, 0)
				k.Transparency = if gap then 1 else 1 - alpha
			end
			local s = split or 0
			for side, list in { [1] = hp.red, [-1] = hp.blue } do
				local g = list[i]
				if g then
					if s > 0.05 then
						g.Size = Vector3.new(width * 0.5, width * 0.4, chord * 0.9)
						g.CFrame = cf * CFrame.new(side * s, side * s * 0.3, 0)
						g.Transparency = 1 - alpha * 0.8
					else
						g.Transparency = 1
					end
				end
			end
		end
	end
	return hp
end

-- A floor bar: a grey-black slab with a cyan line in it (palette darks, no bright disc). set(a, b, width, alpha, glow).
local function newBar(st, withLine)
	local slab = own(st, "Block", FLOOR, Enum.Material.SmoothPlastic, Vector3.one)
	local line = if withLine ~= false then own(st, "Block", CYAN, NEON, Vector3.one) else nil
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
		local mid = (a + b) * 0.5
		local cf = CFrame.lookAlong(mid + UP * 0.1, d.Unit)
		if slab then
			slab.Size = Vector3.new(width, 0.14, len)
			slab.CFrame = cf
			slab.Transparency = 1 - 0.85 * alpha
		end
		if line then
			local g = glow or 0
			line.Size = Vector3.new(width * (0.12 + 0.2 * g), 0.18, len * 0.96)
			line.CFrame = cf * CFrame.new(0, 0.03, 0)
			line.Transparency = 1 - alpha * (0.45 + 0.5 * g)
		end
	end
end

-- A flat grey-black ring on the floor drawn from segments (no RingTorus: it stops drawing past ~30 studs), with a cyan
-- line on its outer edge: the disc edge (law 10). Returns step(t) for addLayer.
local function floorRing(st, center, r0, r1, t0, t1, hold)
	local n = if st.quality == "Reduced" then 14 else 24
	local segs = {}
	for i = 1, n do
		segs[i] = { slab = own(st, "Block", FLOOR, Enum.Material.SmoothPlastic, Vector3.one),
			line = if st.quality ~= "Reduced" or i % 2 == 0 then own(st, "Block", CYAN, NEON, Vector3.one) else nil }
	end
	return function(t)
		if t < t0 then
			for _, s in segs do
				if s.slab then
					s.slab.Transparency = 1
				end
				if s.line then
					s.line.Transparency = 1
				end
			end
			return true
		end
		local k = easeOut(window(t, t0, t1), 2.2)
		local r = r0 + (r1 - r0) * k
		local fade = window(t, hold or (t1 + 0.4), (hold or (t1 + 0.4)) + 0.5)
		local chord = 2 * r * math.sin(math.pi / n) * 1.05
		for i, s in segs do
			local a = (i - 0.5) / n * 2 * math.pi
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local cf = CFrame.lookAlong(center + radial * (r - 0.8) + UP * 0.12, radial:Cross(UP))
			if s.slab then
				s.slab.Size = Vector3.new(1.6, 0.08, chord)
				s.slab.CFrame = cf
				s.slab.Transparency = 0.15 + 0.85 * fade
			end
			if s.line then
				s.line.Size = Vector3.new(0.35, 0.12, chord)
				s.line.CFrame = cf * CFrame.new(0.6, 0.03, 0)
				s.line.Transparency = 0.25 + 0.75 * fade
			end
		end
		stamp(st, "floorRing", r * (1 - fade))
		return fade < 1
	end
end

-- A lightning arc (a pooled BoltStrip pair: cyan body, white core) from a to b, facing the camera.
local function newArc(st)
	local set = lineSetOf(st)
	local ok, bolt = false, nil
	if set then
		ok, bolt = pcall(Line.Bolt, set, { body = 1, strip = "BoltStrip", colour = { emissive = EDGE, core = EDGE:Lerp(WHITE, 0.5) } })
	end
	if ok and bolt then
		-- soft-hero retrofit G04: the BoltStrip mesh pair is a Line bolt (solid jagged body + strip)
		return function(a, b, alpha, width)
			if alpha <= 0.003 or (b - a).Magnitude < 0.2 then
				Line.Hide(bolt)
				return
			end
			local w = width or 2.2
			Line.Pose(bolt, a, b, { alpha = alpha, width = w * 1.28, body = w * 0.5, amp = w * 0.25, kink = w * 0.75 }) -- the strip's zig-zag (G04 block-bolt rule, g = 0.3 w)
		end
	end
	local body = mesh(st, "BoltStrip", { material = NEON, color = EDGE, outline = false, size = Vector3.one, cframe = PARK })
	local core = mesh(st, "BoltStrip", { material = NEON, color = WHITE, outline = false, size = Vector3.one, cframe = PARK })
	return function(a, b, alpha, width)
		local d = b - a
		local len = d.Magnitude
		for _, h in { body, core } do
			if h then
				if alpha <= 0.003 or len < 0.2 then
					h:SetTransparency(1)
				else
					local w = (width or 2.2) * (if h == core then 0.4 else 1)
					local mid = (a + b) * 0.5
					local y = d.Unit
					local cam = toCamera(mid, -y:Cross(UP))
					local x = y:Cross(cam)
					if x.Magnitude < 1e-3 then
						x = y:Cross(Vector3.xAxis)
					end
					x = x.Unit
					local z = x:Cross(y).Unit
					h:SetSize(Vector3.new(w, len, 0.2))
					h:PivotTo(CFrame.fromMatrix(mid, x, y, z) * CFrame.new(0, -len * 0.5, 0))
					h:SetTransparency(1 - alpha * (if h == core then 1 else 0.9))
				end
			end
		end
	end
end

-- ── Hook visuals (Interference) ─────────────────────────────────────────────────────────────────
-- Enemy lookup by id (EnemyReaction's tag), for icons that follow their enemy.
local enemyById = {}
local function findEnemy(id)
	local m = enemyById[id]
	if m and m.Parent and m:GetAttribute("EnemyId") == id then
		return m
	end
	for _, model in CollectionService:GetTagged("BatEnemy") do
		local eid = model:GetAttribute("EnemyId")
		if eid ~= nil then
			enemyById[eid] = model
		end
	end
	m = enemyById[id]
	return if m and m.Parent then m else nil
end

-- Antenna icons (Open channel's Marks): a small frost mast with a cyan tip and two signal chevrons, locked over each
-- marked enemy until the Mark is consumed (the caster's next L11 move publishes the taken ids) or expires. They live
-- outside any cast (own pool, released when the icon ends) and follow their enemy every frame.
local icons = {} -- [enemyId] = { untilAt, parts = { mast, tip, l1, r1, l2, r2 }, born }
local function dropIcon(id)
	local ic = icons[id]
	if ic then
		for _, p in ic.parts do
			releaseOwn(p)
		end
		icons[id] = nil
	end
end

local function addIcon(id, untilAt, now)
	local ic = icons[id]
	if ic then
		ic.untilAt = math.max(ic.untilAt, untilAt)
		return
	end
	local parts = {
		mast = newOwn("Block"), tip = newOwn("Ball"), l1 = newOwn("Block"), r1 = newOwn("Block"), l2 = newOwn("Block"), r2 = newOwn("Block"),
	}
	parts.mast.Color, parts.mast.Material = FROST, Enum.Material.SmoothPlastic
	parts.tip.Color, parts.tip.Material = EDGE, NEON
	for _, key in { "l1", "r1", "l2", "r2" } do
		parts[key].Color, parts[key].Material = if key == "l2" or key == "r2" then WHITE else EDGE, NEON
	end
	icons[id] = { untilAt = untilAt, parts = parts, born = now }
end

local function stepIcons(now)
	if next(icons) == nil then
		return
	end
	local camera = Workspace.CurrentCamera
	for id, ic in icons do
		local model = findEnemy(id)
		local root = model and (model.PrimaryPart or model:FindFirstChild("HumanoidRootPart"))
		if not root or now >= ic.untilAt then
			dropIcon(id)
		else
			local _, size = model:GetBoundingBox()
			local top = root.Position + UP * (size.Y * 0.5 + 2.2)
			local face = if camera then flat(camera.CFrame.Position - top) else Vector3.zAxis
			face = if face.Magnitude > 1e-3 then face.Unit else Vector3.zAxis
			local pop = easeOut(clamp01((now - ic.born) / 0.18), 2)
			local blink = 0.5 + 0.5 * math.sin(now * 9 + #id)
			local fade = window(now, ic.untilAt - 0.4, ic.untilAt)
			local a = pop * (1 - fade)
			local p = ic.parts
			local s = 0.6 + 0.4 * pop
			local cf = CFrame.lookAlong(top, -face)
			p.mast.Size = Vector3.new(0.3, 2.6, 0.3) * s
			p.mast.CFrame = cf * CFrame.new(0, 1.3 * s, 0)
			p.mast.Transparency = 1 - a
			p.tip.Size = Vector3.one * (0.7 + 0.25 * blink) * s
			p.tip.CFrame = cf * CFrame.new(0, 2.7 * s, 0)
			p.tip.Transparency = 1 - a
			for k, key in { "l1", "r1", "l2", "r2" } do
				local outer = k > 2
				local sgn = if k % 2 == 1 then -1 else 1
				local d = (if outer then 1.5 else 0.9) * s
				local part = p[key]
				part.Size = Vector3.new(0.18, (if outer then 1.6 else 1.0) * s, 0.18)
				part.CFrame = cf * CFrame.new(sgn * d, 2.4 * s, 0) * CFrame.Angles(0, 0, sgn * rad(18))
				part.Transparency = 1 - a * (if outer then 0.4 + 0.6 * blink else 1)
			end
		end
	end
end

-- Static on scrambled enemies: a StaticHaze burst (dark pass with white noise specks) at each hit, outliving the cast
-- (it is not tied to the cast's flips, so it keeps flickering while the enemy's next wind-up waits). Once per enemy per
-- 0.4 s so a multi-part move does not stack it.
local staticAt = {}
local function staticOn(st, id, pos, life)
	if not (Species and Species.StaticHaze and Flip) or typeof(pos) ~= "Vector3" then
		return
	end
	local now = os.clock()
	if staticAt[id] and now - staticAt[id] < 0.4 then
		return
	end
	staticAt[id] = now
	pcall(Flip.Burst, LIB, "StaticHaze", { castId = st.castId .. ":static", quality = st.quality, speciesId = KIT_ID,
		at = cameraFacing(pos + UP * 1.5), size = 14, lifetime = life or 1.6, passes = { "dark", "emissive" }, color = TINT_STATIC })
end

-- Every L11 cast: static on each enemy its pulses hit, cyan arcs from the crest to each enemy Open channel marked
-- (CastPulse scramble.arc), the icons of the Marks this move took dropped, and (on F) icons on every enemy it marked.
local function hookLayer(st)
	local sc = st.scramble
	if sc and type(sc.arcs) == "table" then
		for _, id in sc.arcs.ids or {} do
			dropIcon(id)
		end
	end
	local seen = 0
	local arcs = {}
	local delay = (sc and sc.delay) or 0.8
	addLayer(st, function(t)
		while seen < #st.pulses do
			seen += 1
			local p = st.pulses[seen]
			local arc = type(p.scramble) == "table" and p.scramble.arc and p.scramble or nil
			if arc and typeof(p.point) == "Vector3" then
				table.insert(arcs, { to = p.point, set = newArc(st), at = t, seed = #arcs + 1 })
				zap(st, p.point + UP * 2, 26, 0.5, TINT_EDGE)
				cue("ChannelArc", st, p.point)
			end
			for _, r in p.targets or {} do
				if type(r) == "table" and r.enemyId ~= nil and typeof(r.position) == "Vector3" then
					staticOn(st, r.enemyId, r.position, delay + 1.0)
					if st.slot == "F" then
						addIcon(r.enemyId, serverNow() + 6, serverNow())
					end
				end
			end
		end
		local alive = false
		local from = crestPoint(st)
		for _, a in arcs do
			local age = t - a.at
			local alpha = (1 - window(age, 0.25, 0.5)) * (0.7 + 0.3 * math.abs(glitch(t, a.seed)))
			if from and age < 0.5 then
				local mid = (from + a.to) * 0.5 + UP * (4 + 2 * glitch(t, a.seed * 3)) + rightOf(flat(a.to - from).Unit) * 2 * glitch(t, a.seed * 7)
				a.set(from, mid, alpha, 2.0)
				if not a.set2 then
					a.set2 = newArc(st)
				end
				a.set2(mid, a.to + UP * 1.5, alpha, 2.0)
				stamp(st, "channelArcs", (a.to - from).Magnitude * alpha)
				alive = true
			else
				a.set(Vector3.zero, Vector3.zero, 0)
				if a.set2 then
					a.set2(Vector3.zero, Vector3.zero, 0)
				end
			end
		end
		return alive or t < st.tailUntil
	end)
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

-- ── Skinned plan rig (rebuilt L11: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "NeckMid", 0.4 }, { "Head", 0.6 } },
	crest = { { "Head", 0.4 } },
	tail = { { "TailFan", 0.8 } },
	wingL = { { "WingL", 0.6 }, { "WristL", 0.2 } },
	wingR = { { "WingR", 0.6 }, { "WristR", 0.2 } },
	legL = { { "LegL", 0.85 }, { "FootL", -0.35 } },
	legR = { { "LegR", 0.85 }, { "FootR", -0.35 } },
}
local BONE_GAIN = 0.9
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
	local species = model:GetAttribute("SpeciesId") or "L11"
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
	L11.BoneRig = rig -- Studio check: L11.BoneRig.map / .swap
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


-- A low floor front across a fan (grey-black segments with a cyan line): it covers the fan at the first damaging frame
-- (law 10) and reads as the signal's scan across the floor, never as a bright disc.
local function fanFront(st, origin, dir, radius, half, from, to)
	local n = if st.quality == "Reduced" then 5 else 7
	local segs = {}
	for i = 1, n do
		segs[i] = own(st, "Block", FLOOR, Enum.Material.SmoothPlastic, Vector3.one)
	end
	local line = if st.quality ~= "Reduced" then own(st, "Block", CYAN, NEON, Vector3.one) else nil
	local yaw0 = math.atan2(dir.X, dir.Z)
	return function(t)
		local fk = if t < from then 0 else window(t, from, to)
		local alpha = if t < from then 0 else 1 - window(t, to + 0.12, to + 0.35)
		local r = math.max(2, radius * easeOut(fk, 2)) * 0.92
		local span = half * 0.9
		local chord = 2 * r * math.sin(span / n) * 1.05
		for i, seg in segs do
			if seg then
				if alpha <= 0.003 then
					seg.Transparency = 1
				else
					local a = yaw0 - span + (i - 0.5) / n * 2 * span
					local radial = Vector3.new(math.sin(a), 0, math.cos(a))
					seg.Size = Vector3.new(1.2, 0.06, chord)
					seg.CFrame = CFrame.lookAlong(origin + radial * (r - 0.6) + UP * 0.12, radial:Cross(UP))
					seg.Transparency = 1 - 0.85 * alpha
				end
			end
		end
		if line then
			if alpha <= 0.003 then
				line.Transparency = 1
			else
				-- the scan line: a cyan chord across the front's middle
				local radial = Vector3.new(math.sin(yaw0), 0, math.cos(yaw0))
				line.Size = Vector3.new(2 * r * math.sin(span) * 0.95, 0.1, 0.3)
				line.CFrame = CFrame.lookAlong(origin + radial * (r * math.cos(span) - 0.3) + UP * 0.16, radial)
				line.Transparency = 1 - 0.7 * alpha
			end
		end
		stamp(st, "front", r * (1 - fk) * alpha)
	end
end

-- The hoop plane's normal: `tilt` degrees up from lying flat (0 = flat on the floor, 90 = standing upright facing back
-- along `dir`), rolled `roll` degrees about `dir` and yawed `yaw` degrees about the vertical.
local function hoopNormal(dir, tilt, roll, yaw)
	local n0 = UP * math.cos(rad(tilt)) - dir * math.sin(rad(tilt))
	local n = CFrame.fromAxisAngle(dir, rad(roll or 0)):VectorToWorldSpace(n0)
	if yaw and yaw ~= 0 then
		n = CFrame.fromAxisAngle(UP, rad(yaw)):VectorToWorldSpace(n)
	end
	return n.Unit
end

-- M1 · Loop zap. Each beat: a head tilt throws a flat loop of signal from the crest that flies out over the fan and
-- widens to 20 across; it stands tilted (50 degrees up, rolled toward the tilt) so it reads as an ellipse ~15 tall.
-- Where it hits it glitches: the segments tear sideways and red/blue colour-split ghosts peel off.
local function loopBeat(st, opts)
	local origin, dir, right = frameOf(st)
	local fp = opts.fp or st.footprint or {}
	local po = typeof(fp.origin) == "Vector3" and fp.origin or origin
	local pd = (typeof(fp.direction) == "Vector3" and unitFlat(fp.direction, dir)) or dir
	local radius = fp.radius or 24
	local launch, hitAt = opts.launch, opts.hit
	local r1 = opts.r1 or 10
	local tilt, roll = opts.tilt or 50, opts.roll or 0
	local normal = hoopNormal(pd, tilt, roll, opts.yaw)
	local hoop = newHoop(st, opts.segments or (if st.quality == "Reduced" then 10 else 14), { seed = opts.seed or 1, width = opts.width })
	local front = fanFront(st, po, pd, radius, rad((fp.angle or 120) / 2), hitAt - 0.07, hitAt + 0.01)
	local rise = r1 * math.sin(rad(tilt)) + 0.8 + (opts.raise or 0)
	local target = po + pd * (radius * (opts.reach or 0.55)) + UP * rise
	local fired, glitched = false, false
	return function(t)
		front(t)
		if t < launch then
			stamp(st, "loopLoad", window(t, st.windupAt, launch))
			return true
		end
		local from = crestPoint(st) or (po + UP * 3)
		local k = easeOut(window(t, launch, hitAt), 1.6)
		local r = 1.5 + (r1 - 1.5) * k
		local pos = from:Lerp(target, k)
		local tear = window(t, hitAt - 0.01, hitAt + 0.02) * (1 - window(t, hitAt + 0.05, hitAt + 0.3))
		local fade = window(t, hitAt + 0.12, st.tailUntil)
		local alpha = 1 - fade ^ 1.3
		hoop.set(pos, normal, r * (1 + 0.08 * tear), alpha, tear, t, (opts.split or 1.2) * tear + (opts.ghost or 0) * alpha)
		stamp(st, opts.name or "loop", 2 * r * math.sin(rad(tilt)) * alpha)
		if not fired and t >= launch then
			fired = true
			cue("LoopZap", st, from)
		end
		if not glitched and t >= hitAt then
			glitched = true
			zap(st, pos, r1 * 4, 0.45)
			if opts.flash then
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(pos), size = 7, lifetime = 0.2, color = TINT_EDGE })
			end
		end
		return t < st.tailUntil
	end
end

local function loopPerform(st, side, big)
	local r0 = st.releaseAt
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.2)
		if big then
			-- finisher: the head cocks back, then snaps forward with the wings half open
			headTilt(motion, 0, 35, load)
			headTilt(motion, 0, -28, strike)
			crestUp(motion, 40, load)
			wingsOpen(motion, 40, -15, strike)
			pose(motion, "jaw", rot(-30, 0, 0), strike)
			turnBody(motion, -8, 0, strike)
		else
			headTilt(motion, side * 38, 6, load)
			headTilt(motion, -side * 12, -16, strike)
			pose(motion, "jaw", rot(-18, 0, 0), strike)
			wingsOpen(motion, 12, 0, strike)
			pose(motion, "tail", rot(10, side * 12, 0), strike)
		end
	end
end

function Moves.M1(st)
	local r0 = st.releaseAt
	local hitAt = math.max(st.contactAt or r0, r0 + 0.02)
	if st.finisher or st.beat == 4 then
		-- 4: one big loop 24 across, standing near upright (leaned back 30), yawed 25 so it reads as an ellipse, flies
		-- down the short lane with red and blue ghosts trailing; a grey-black bar marks the lane on the floor.
		local origin, dir, right = frameOf(st)
		local fp = st.footprint or {}
		local length = fp.length or 45
		local width = fp.width or 14
		local dur = math.max(0.1, sweepOf(st))
		local p1 = st.parts[1]
		local at = (type(p1) == "table" and p1.at) or st.contactAt
		local hoop = newHoop(st, if st.quality == "Reduced" then 12 else 18, { seed = 4, width = 1.6 })
		local normal = hoopNormal(dir, 60, 0, 25)
		local lane = newBar(st)
		local light = castLight(st, EDGE, 20)
		local fired = false
		loopPerform(st, 1, true)
		addLayer(st, function(t)
			if t < r0 - 0.06 then
				stamp(st, "loopLoad", window(t, st.windupAt, r0))
				return true
			end
			local from = crestPoint(st) or (origin + UP * 3)
			local k = window(t, at, at + dur)
			local grow = easeOut(window(t, r0 - 0.06, at), 2)
			local r = 3 + 9 * grow
			local along = 5 + (length * 0.72 - 5) * k ^ 1.4
			local centre = origin + dir * along + UP * (r * math.sin(rad(60)) + 0.8)
			local pos = from:Lerp(centre, grow)
			local tear = 0.35 * window(t, at, at + 0.04) * (1 - window(t, at + dur, at + dur + 0.25))
			local fade = window(t, at + dur, st.tailUntil)
			hoop.set(pos, normal, r, 1 - fade ^ 1.3, tear, t, 1.6 + 1.4 * k)
			stamp(st, "bigLoop", 2 * r * math.sin(rad(60)) * (1 - fade))
			lane(origin + dir * 2, origin + dir * (2 + (length - 3) * window(t, at - 0.04, at + 0.02)), width * 0.9, if t < at - 0.04 then 0 else 1 - fade, 0.4 * (1 - k))
			moveLight(light, pos, 1.4 * grow * (1 - fade))
			if not fired and t >= at then
				fired = true
				cue("LoopFinisher", st, pos)
				zap(st, pos, 50, 0.5, TINT_EDGE)
				burst(st, "Impact", "SpeedCone", { at = CFrame.lookAlong(origin + UP * 4, dir), size = 20, lifetime = 0.4, direction = dir })
				staticHaze(st, pos, 30, 0.9)
			end
			return t < st.tailUntil
		end)
	elseif st.beat == 3 then
		-- 3: two loops crossing, low-left then high-right (MULTI part 1 and 2, 0.1 s apart).
		local parts = (st.footprint or {}).parts or {}
		local a1, a2 = partAt(st, 1), partAt(st, 2)
		addLayer(st, loopBeat(st, { fp = parts[1], launch = r0 - 0.06, hit = a1, r1 = 9, tilt = 48, roll = -40, seed = 3, name = "loopLow", width = 1.4 }))
		addLayer(st, loopBeat(st, { fp = parts[2], launch = a2 - 0.08, hit = a2, r1 = 9, tilt = 56, roll = 40, seed = 5, raise = 3, reach = 0.6, name = "loopHigh", width = 1.4 }))
		st.perform = function(t, motion)
			local load = smooth(window(t, st.windupAt, a1 - 0.03))
			local s1 = smooth(window(t, a1 - 0.06, a1 + 0.03)) * (1 - smooth(window(t, a2 - 0.04, a2)))
			local s2 = smooth(window(t, a2 - 0.06, a2 + 0.03)) * (1 - smooth(window(t, a2 + 0.15, st.tailUntil)))
			headTilt(motion, -30, 4, load * (1 - s1))
			headTilt(motion, -20, -14, s1)
			headTilt(motion, 30, -14, s2)
			pose(motion, "jaw", rot(-20, 0, 0), s1 + s2)
			wingsOpen(motion, 18, 0, s1 + s2)
		end
	else
		-- 1 and 2: the head tilts right (beat 1) or left (beat 2) and the loop leans that way.
		local side = if st.beat == 2 then -1 else 1
		addLayer(st, loopBeat(st, { launch = r0 - 0.06, hit = hitAt, r1 = 10, tilt = 50, roll = side * 35, seed = st.beat or 1, flash = true, width = 1.7 }))
		loopPerform(st, side, false)
	end
end

-- E · Icewire rail (BEAM L-L, four pulses at 0/0.3/0.6/0.9). The crest fires an uplink to an ice relay knot 24 up, 22
-- ahead and 5 to the right; from the knot the rail (a cyan cylinder with a white core, static-grey haze along it) runs
-- down to the floor at the lane end. It holds 1 s while trains of white data packets race up the uplink and down the
-- rail, one train per pulse, each flashing the grey-black floor scan bars it passes over. Then it glitches out.
local E_KNOT_UP, E_KNOT_AHEAD, E_KNOT_SIDE, E_END_SIDE = 24, 22, 13, -8 -- Studio: the rail crosses the view (not end-on)

local function newRod(st, color, material)
	return own(st, "Cylinder", color, material or NEON, Vector3.one, "beam")
end

local function setRod(p, a, b, d, alpha)
	if not p then
		return
	end
	local v = b - a
	local len = v.Magnitude
	if alpha <= 0.003 or len < 0.05 then
		p.Transparency = 1
		return
	end
	p.Size = Vector3.new(len, d, d)
	p.CFrame = CFrame.lookAlong((a + b) * 0.5, v.Unit) * CFrame.Angles(0, math.pi / 2, 0)
	p.Transparency = 1 - alpha
end

function Moves.E(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local p1fp = (fp.parts and fp.parts[1]) or fp
	local lo = typeof(p1fp.origin) == "Vector3" and p1fp.origin or origin
	local length = p1fp.length or 95
	local width = p1fp.width or 26
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = {}
	for i = 1, 4 do
		at[i] = partAt(st, i)
	end
	local holdEnd = at[4] + 0.2
	local knot = lo + dir * E_KNOT_AHEAD + right * E_KNOT_SIDE + UP * E_KNOT_UP
	local laneEnd = lo + dir * (length - 1) + right * E_END_SIDE + UP * 1.2
	local uplink = { body = newRod(st, EDGE), core = newRod(st, WHITE) }
	local rail = { body = newRod(st, CYAN), core = newRod(st, WHITE), edge = if reduced then nil else newRod(st, EDGE) }
	local knotParts = {
		a = own(st, "Block", FROST, Enum.Material.SmoothPlastic, Vector3.one, "boulder"),
		b = own(st, "Block", FROST, Enum.Material.SmoothPlastic, Vector3.one, "boulder"),
		glow = own(st, "Ball", EDGE, NEON, Vector3.one, "orb"),
		core = own(st, "Ball", WHITE, NEON, Vector3.one, "bead"),
	}
	-- floor: two lane edge bars and scan bars across the lane
	local edges = { newBar(st), newBar(st) }
	local nBars = if reduced then 6 else 11
	local bars = {}
	for j = 1, nBars do
		bars[j] = { set = newBar(st), along = (j - 0.5) / nBars * length, glow = 0 }
	end
	-- packet trains (two sets, alternating pulses), four cubes each
	local trains = {}
	for s = 1, 2 do
		trains[s] = {}
		for c = 1, (if reduced then 2 else 4) do
			trains[s][c] = own(st, "Block", WHITE, NEON, Vector3.one)
		end
	end
	local light = castLight(st, EDGE, 26)
	local hazes, fired = false, {}
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.05))
		local hold = smooth(window(t, r0 - 0.08, r0)) * (1 - smooth(window(t, holdEnd, st.tailUntil - 0.2)))
		local kick = 0
		for i = 1, 4 do
			kick = math.max(kick, 1 - window(t, at[i], at[i] + 0.12))
		end
		crestUp(motion, 45, load)
		crestUp(motion, 70, hold)
		brace(motion, load + hold, 0.5)
		wingsOpen(motion, 55, -25, hold)
		wingsOpen(motion, 20, 0, load * (1 - hold))
		pose(motion, "jaw", rot(-32, 0, 0), hold)
		turnBody(motion, 6 + 4 * kick * hold, 0, load + hold)
	end
	addLayer(st, function(t)
		if t < r0 - 0.08 then
			stamp(st, "railLoad", window(t, st.windupAt, r0))
			return true
		end
		local from = crestPoint(st) or (origin + UP * 3)
		local up = easeOut(window(t, r0 - 0.08, r0), 2)
		local run = easeOut(window(t, r0 - 0.02, at[1]), 1.5)
		local out = window(t, holdEnd, st.tailUntil - 0.25)
		local flicker = if out > 0 then (if glitch(t, 9) > 0.2 then 0.35 else 1) else 1
		local alpha = (1 - out) * flicker
		-- the uplink (crest -> knot) and the rail (knot -> lane end)
		local upTip = from:Lerp(knot, up)
		setRod(uplink.body, from, upTip, 2.2, alpha * 0.95)
		setRod(uplink.core, from, upTip, 0.6, alpha)
		local railTip = knot:Lerp(laneEnd, run)
		local pulse = 0
		for i = 1, 4 do
			pulse = math.max(pulse, 1 - window(t, at[i], at[i] + 0.15))
		end
		local thick = 5.5 + 1.0 * pulse
		setRod(rail.body, knot, railTip, thick, if up >= 1 then alpha * 0.9 else 0)
		setRod(rail.core, knot, railTip, 2.0 + 0.5 * pulse, if up >= 1 then alpha else 0)
		setRod(rail.edge, knot, railTip, thick + 1.0, if up >= 1 then alpha * 0.35 else 0)
		stamp(st, "rail", (railTip - knot).Magnitude * alpha)
		-- the relay knot: a frost diamond with a cyan glow and a white core, spinning
		local spin = (t - r0) * 4
		local kOn = up * (1 - out)
		local kcf = CFrame.new(knot) * CFrame.Angles(0, spin, 0)
		if knotParts.a then
			knotParts.a.Size = Vector3.new(3.2, 3.2, 3.2) * (0.5 + 0.5 * kOn)
			knotParts.a.CFrame = kcf * CFrame.Angles(rad(45), 0, rad(45))
			knotParts.a.Transparency = 1 - kOn
		end
		if knotParts.b then
			knotParts.b.Size = Vector3.new(2.4, 4.6, 2.4) * (0.5 + 0.5 * kOn)
			knotParts.b.CFrame = kcf * CFrame.Angles(0, rad(45), 0)
			knotParts.b.Transparency = 1 - kOn * 0.9
		end
		if knotParts.glow then
			knotParts.glow.Size = Vector3.one * (3.6 + 1.2 * pulse)
			knotParts.glow.CFrame = kcf
			knotParts.glow.Transparency = 1 - kOn * 0.55
		end
		if knotParts.core then
			knotParts.core.Size = Vector3.one * (1.6 + 0.8 * pulse)
			knotParts.core.CFrame = kcf
			knotParts.core.Transparency = 1 - kOn
		end
		stamp(st, "relayKnot", (E_KNOT_UP + 2) * kOn)
		moveLight(light, knot, 2.0 * kOn * (0.6 + 0.4 * pulse))
		-- floor: lane edges and scan bars, in place at the first damaging frame (law 10)
		local floorOn = if t < at[1] - 0.04 then 0 else (1 - window(t, st.tailUntil - 0.6, st.tailUntil))
		local halfW = width * 0.5 * 0.94
		for s, e in edges do
			local side = if s == 1 then 1 else -1
			e(lo + right * side * halfW, lo + right * side * halfW + dir * length * 0.98, 1.4, floorOn, 0.3)
		end
		-- packets: each pulse sends one train up the uplink and down the rail
		local frontAlong = -1
		for i = 1, 4 do
			local set = trains[(i - 1) % 2 + 1]
			local t0 = at[i] - 0.12
			local age = t - t0
			if age >= 0 and age < 0.5 and set then
				for c, cube in set do
					local s = age * 3.2 - (c - 1) * 0.06 -- 0..1 up the uplink, 1..2 down the rail
					if cube then
						if s < 0 or s > 2 then
							cube.Transparency = 1
						else
							local p = if s < 1 then from:Lerp(knot, s) else knot:Lerp(laneEnd, s - 1)
							cube.Size = Vector3.one * (if c == 1 then 1.6 else 1.1)
							cube.CFrame = CFrame.new(p) * CFrame.Angles(t * 7, t * 5, 0)
							cube.Transparency = 0
							if c == 1 and s > 1 then
								frontAlong = math.max(frontAlong, length * (s - 1))
							end
						end
					end
				end
			elseif set and age >= 0.5 and (i >= 3 or at[i + 2] - 0.12 > t) then
				for _, cube in set do
					if cube then
						cube.Transparency = 1
					end
				end
			end
			if not fired[i] and t >= at[i] then
				fired[i] = true
				cue("RailPulse", st, knot)
				sburst(st, "DataBurst", { at = cameraFacing(knot), size = 30, lifetime = 0.5, color = TINT_EDGE })
				sburst(st, "DataBurst", { at = cameraFacing(laneEnd + UP * 2), size = 40, lifetime = 0.6, color = TINT })
				if i == 1 then
					zap(st, laneEnd + UP * 3, 50, 0.5, TINT_EDGE)
					burst(st, "Impact", "ImpactFlash", { at = cameraFacing(from), size = 6, lifetime = 0.2, color = TINT_EDGE })
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(lo + dir * 30 + UP * 0.3), size = 26, lifetime = 0.7, color = TINT })
				end
			end
		end
		for _, b in bars do
			if frontAlong >= 0 and math.abs(frontAlong - b.along) < 6 then
				b.glow = 1
			else
				b.glow = math.max(0, b.glow - 0.08)
			end
			local c = lo + dir * b.along
			b.set(c - right * halfW, c + right * halfW, 2.0, floorOn, b.glow)
		end
		stamp(st, "scanBars", length * floorOn)
		-- the dark layer: static haze along the rail while it holds
		if not hazes and t >= at[1] then
			hazes = true
			for k = 1, (if reduced then 2 else 4) do
				local p = knot:Lerp(laneEnd, (k - 0.5) / (if reduced then 2 else 4))
				staticHaze(st, p + UP * 2, 30, math.max(0.6, holdEnd - t + 0.3))
			end
		end
		return t < st.tailUntil
	end)
end

-- F · Open channel (MARK D-S r16, 14 ahead). The crest rises; a rabbit-ear antenna 16 tall rises at the disc centre
-- (two frost-edged black rods spread 30 degrees, cyan beacons on the tips); broadcast rings pulse off the tips; at
-- contact lock lines snap from the tips to every enemy hit and an antenna icon locks over each (the hook layer).
local F_ANT = 16

function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or origin
	local radius = fp.radius or 16
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local at = st.contactAt or r0
	local rods = {}
	for s = -1, 1, 2 do
		rods[s] = {
			core = own(st, "Block", IRON, Enum.Material.SmoothPlastic, Vector3.one, "rod"),
			frost = own(st, "Block", FROST, Enum.Material.SmoothPlastic, Vector3.one, "rod"),
			tip = own(st, "Ball", EDGE, NEON, Vector3.one, "orb"),
			hot = if not reduced then own(st, "Ball", WHITE, NEON, Vector3.one, "bead") else nil,
		}
	end
	local hub = own(st, "Block", IRON, Enum.Material.SmoothPlastic, Vector3.one, "shell")
	local lines = {}
	local light = castLight(st, EDGE, 22)
	local rung = 0
	local seenPulses = 0
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0))
		local hold = 1 - smooth(window(t, at + 0.3, st.tailUntil - 0.1))
		crestUp(motion, 65, load * hold)
		pose(motion, "head", rot(0, 22 * math.sin((t - st.windupAt) * 14), 0), load * hold) -- tuning: the head scans
		wingsOpen(motion, 28, -10, load * hold)
		pose(motion, "jaw", rot(-14, 0, 0), smooth(window(t, r0 - 0.05, at)) * hold)
	end
	addLayer(st, function(t)
		local rise = easeOut(window(t, st.windupAt + 0.05, at), 2)
		local fade = window(t, st.tailUntil - 0.35, st.tailUntil)
		local alpha = 1 - fade
		local h = F_ANT * rise
		local toCam = towardCamera(center)
		local across = Vector3.new(-toCam.Z, 0, toCam.X) -- the V opens across the view, so both ears read
		local tips = {}
		for s, r in pairs(rods) do
			local base = center + across * s * 0.8
			local tip = center + across * s * (0.8 + h * math.tan(rad(15))) + UP * h
			tips[s] = tip
			local v = tip - base
			local len = v.Magnitude
			if len > 0.1 and alpha > 0.003 then
				local cf = CFrame.lookAlong((base + tip) * 0.5, v.Unit)
				if r.core then
					r.core.Size = Vector3.new(0.9, 0.9, len)
					r.core.CFrame = cf
					r.core.Transparency = 1 - alpha
				end
				if r.frost then
					r.frost.Size = Vector3.new(0.35, 0.35, len * 0.98)
					r.frost.CFrame = cf * CFrame.new(0.5, 0.5, 0)
					r.frost.Transparency = 1 - alpha
				end
				if r.tip then
					r.tip.Size = Vector3.one * (1.6 + 0.6 * math.abs(glitch(t, s + 3)))
					r.tip.CFrame = CFrame.new(tip)
					r.tip.Transparency = 1 - alpha
				end
				if r.hot then
					r.hot.Size = Vector3.one * 0.8
					r.hot.CFrame = CFrame.new(tip)
					r.hot.Transparency = 1 - alpha
				end
			else
				for _, p in r do
					p.Transparency = 1
				end
			end
		end
		if hub then
			hub.Size = Vector3.new(2.6, 1.2 * rise, 2.6)
			hub.CFrame = CFrame.new(center + UP * 0.6 * rise)
			hub.Transparency = if rise > 0.02 then 1 - alpha else 1
		end
		stamp(st, "antenna", h * alpha)
		moveLight(light, center + UP * h, 1.6 * rise * alpha)
		-- broadcast rings off the tips: three, from the release on
		local nextRing = r0 - 0.05 + rung * 0.16
		if rung < 3 and t >= nextRing and rise > 0.5 then
			rung += 1
			for s, tip in tips do
				if not reduced or s > 0 then
					burst(st, "Energy", "RingPulse", { at = cameraFacing(tip), size = 10 + 4 * rung, lifetime = 0.45, color = TINT_EDGE })
				end
			end
			if rung == 1 then
				cue("ChannelOpen", st, center)
			end
		end
		-- lock lines from the tips to every enemy this cast hit (from its pulses)
		while seenPulses < #st.pulses do
			seenPulses += 1
			for _, r in st.pulses[seenPulses].targets or {} do
				if type(r) == "table" and typeof(r.position) == "Vector3" and #lines < (if reduced then 6 else 12) then
					local s = if #lines % 2 == 0 then 1 else -1
					table.insert(lines, { to = r.position, side = s, at = t, part = own(st, "Block", EDGE, NEON, Vector3.one, "line") })
					zap(st, r.position + UP * 2, 20, 0.4, TINT_EDGE)
				end
			end
		end
		for _, l in lines do
			local p = l.part
			local tip = tips[l.side]
			if p and tip then
				local age = t - l.at
				local draw = easeOut(clamp01(age / 0.08), 2)
				local la = (1 - window(age, 0.3, 0.6)) * alpha
				local b = tip:Lerp(l.to + UP * 2, draw)
				local v = b - tip
				if v.Magnitude > 0.1 and la > 0.003 then
					p.Size = Vector3.new(0.28, 0.28, v.Magnitude)
					p.CFrame = CFrame.lookAlong((tip + b) * 0.5, v.Unit)
					p.Transparency = 1 - la
				else
					p.Transparency = 1
				end
			end
		end
		if t >= at and not st.opened then
			st.opened = true
			zap(st, center + UP * (F_ANT * 0.8), 40, 0.5, TINT_EDGE)
			staticHaze(st, center + UP * 5, 30, 1.0)
		end
		return t < st.tailUntil
	end)
	addLayer(st, floorRing(st, center, radius * 0.86, radius * 0.98, at - 0.08, at, st.tailUntil - 0.5))
end

-- True when a point sits in the corridor between the camera and `target` (it would cover the caster).
local function blocksView(pos, target)
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local c = camera.CFrame.Position
	local seg = flat(target - c)
	local len = seg.Magnitude
	if len < 1e-3 then
		return false
	end
	local d = flat(pos - c)
	local along = d:Dot(seg.Unit)
	local lateral = (d - seg.Unit * along).Magnitude
	return along > 0 and along < len + 3 and lateral < 5 + 0.15 * along
end

-- Distance fade near the camera: 0 within `inner` studs, 1 beyond inner + span (no wall encloses or crosses the camera).
local function awayFromCamera(pos, inner, span)
	local camera = Workspace.CurrentCamera
	if not camera then
		return 1
	end
	return clamp01(((camera.CFrame.Position - pos).Magnitude - inner) / span)
end

-- R · Frequency hop (BLINK, three F-M x0.85 fans). It flickers between three spots and fires from each (rework r1,
-- lead return 3 Dec): the identity is the three colour-split ghosts of the puffbird, red at the first spot, blue at the
-- second, cyan at the third (where the real bird lands), each 2.4x the body (about 15 tall) and each firing a forked
-- bolt that arcs up off its crest and down into the pack. The ghosts stay, flickering, until the tail, so the held
-- frame (third fire) shows all three with the third bolt landing and the first two re-firing echo bolts. Spectrum bars
-- are few, short dark-glass panes with cyan tops standing only round each bolt's impact, never in the camera-caster
-- corridor. Ghost transparency follows the law 11 warning factor at the ghost's footprint (warnings win).
local R_GHOST_SCALE = 1.55 -- the ghost body: 5.8 x 1.55 ~ 9 tall, plus the hover
local R_BOLT_APEX = 19 -- studs above the floor: the bolt's arc top (R 16+)

local function ghostOf(st, color)
	-- the caster's own L11 puffbird, on manual (avatar) casts too: the ghosts are the pet's power made visible
	local model = (st.kind == "pet" and st.model) or companionModel(st.userId)
	if not model then
		return nil
	end
	local ok, copy = pcall(function()
		local was = model.Archivable
		model.Archivable = true
		local c = model:Clone()
		model.Archivable = was
		return c
	end)
	if not ok or not copy then
		return nil
	end
	copy:SetAttribute("SpeciesId", nil)
	copy:SetAttribute("OwnerUserId", nil)
	local parts = {}
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			if d.Transparency < 0.99 then -- only the body's visible pieces (articulation pivots stay invisible)
				table.insert(parts, d)
			end
			d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			d.Material = NEON
			d.Color = color
			d.Transparency = 1
			d.LocalTransparencyModifier = 0
		elseif d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Decal") or d:IsA("Texture") or d:IsA("SurfaceAppearance")
			or d:IsA("LayerCollector") or d:IsA("ParticleEmitter") or d:IsA("Light") or d:IsA("Sound") or d:IsA("Highlight") or d:IsA("Beam") or d:IsA("Trail") then
			d:Destroy()
		end
	end
	-- the crest in the body's pivot frame (bolts leave from here), measured before scaling
	local pivot = model:GetPivot()
	local rig = rigOf(model)
	local cg = rig and rig.byName[CHANNEL.crest]
	local crestWorld = if cg and cg.pivot then (cg.pivot.CFrame * CFrame.new(0, 0.6, 0)).Position else pivot.Position + UP * 2.5
	local crestLocal = pivot:PointToObjectSpace(crestWorld)
	local hover = pivot.Position.Y - (st.floorY or pivot.Position.Y)
	pcall(function()
		copy:ScaleTo(R_GHOST_SCALE)
	end)
	copy.Name = "L11Ghost"
	copy.Parent = getFolder()
	st.extra = st.extra or {}
	table.insert(st.extra, copy)
	return { model = copy, parts = parts, shown = -1, crest = crestLocal * R_GHOST_SCALE, lift = math.max(0, hover) * R_GHOST_SCALE }
end

-- alpha 0..1; warnings win: faded by the law 11 factor sampled at the ghost's feet and front/back/sides.
local function showGhost(st, g, cf, alpha)
	if not g then
		return
	end
	if alpha > 0.003 then
		g.model:PivotTo(cf)
		local floorY = st.floorY or (cf.Position.Y - g.lift)
		local f = 1
		for _, o in { Vector3.zero, Vector3.new(5, 0, 0), Vector3.new(-5, 0, 0), Vector3.new(0, 0, 5), Vector3.new(0, 0, -5) } do
			f = math.min(f, law11Factor(cf * o, floorY))
		end
		if f < 1 then
			stats.law11Faded += 1
		end
		alpha *= f
	end
	local tr = if alpha <= 0.003 then 1 else 1 - alpha
	if math.abs(tr - g.shown) > 0.01 then
		g.shown = tr
		for _, p in g.parts do
			p.Transparency = tr
		end
	end
	return 1 - tr
end

function Moves.R(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local parts = fp.parts or {}
	local reduced = st.quality == "Reduced"
	local r0 = st.releaseAt
	local nBars = if reduced then 3 else 5
	local colors = { RED, BLUE, EDGE }
	local tints = { TINT_RED, TINT_BLUE, TINT_EDGE }
	local fires = {}
	for i = 1, 3 do
		local pfp = parts[i] or fp
		local po = typeof(pfp.origin) == "Vector3" and pfp.origin or origin
		local pd = (typeof(pfp.direction) == "Vector3" and unitFlat(pfp.direction, dir)) or dir
		local radius = pfp.radius or 27
		local at = partAt(st, i)
		local bars = {}
		for j = 1, nBars do
			bars[j] = {
				glass = mesh(st, "GlassPane", { material = Enum.Material.SmoothPlastic, color = STATIC, outline = false, size = Vector3.one, cframe = PARK }),
				top = mesh(st, "GlassPane", { material = NEON, color = EDGE, outline = false, size = Vector3.one, cframe = PARK }),
			}
		end
		-- the shot lands in the pack: the middle of this fan
		local impact = po + pd * (radius * 0.55)
		impact = Vector3.new(impact.X, st.floorY or po.Y, impact.Z)
		-- the ghost stands at the spot, stepped 2.5 studs outward (away from the caster's corridor)
		local side = if i == 2 then 1 elseif i == 1 then -1 else -0.6
		local spot = po + rightOf(pd) * (2.5 * side) + pd * 7 -- a step into its fan: off the camera at the gate view
		fires[i] = { po = po, pd = pd, radius = radius, half = rad((pfp.angle or 140) / 2), at = at, bars = bars,
			impact = impact, spot = spot, color = colors[i], tint = tints[i],
			bolt = { newArc(st), newArc(st) }, echo = if reduced then nil else { newArc(st), newArc(st) },
			front = fanFront(st, po, pd, radius, rad((pfp.angle or 140) / 2), at - 0.07, at + 0.01), fired = false }
	end
	-- the three ghosts (red, blue, cyan), one per spot
	local ghosts = {}
	for i = 1, 3 do
		ghosts[i] = ghostOf(st, colors[i])
	end
	-- no puffbird to copy (a stand-in caster): three thin colour-split slabs stand at the spots instead
	local slabs = nil
	if not ghosts[1] then
		slabs = { own(st, "Block", EDGE, NEON, Vector3.one, "line"), own(st, "Block", RED, NEON, Vector3.one, "line"), own(st, "Block", BLUE, NEON, Vector3.one, "line") }
	end
	local landAt = fires[3].at - 0.02
	local tailFade0, tailFade1 = st.tailUntil - 0.5, st.tailUntil - 0.1
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0 - 0.04))
		crestUp(motion, 30, load)
		wingsOpen(motion, 15, 0, load)
		brace(motion, load, 0.4)
		-- S6 play: the posed release stays on screen, then the hop. Fix 10 Dec: the bird is hidden only while a ghost
		-- shows on screen (alpha after the camera and law 11 fades), so no frame shows neither the bird nor a ghost
		local ghostUp = (st.hopGhostAlpha or 0) > 0.4 -- a law-11-faded ghost (~0.25) does not count as shown
		motion.hidden = motion.hidden or (t > r0 + 0.03 and t < landAt and ghostUp)
		if t >= landAt then
			local snap = smooth(window(t, landAt, landAt + 0.05)) * (1 - smooth(window(t, landAt + 0.3, st.tailUntil)))
			wingsOpen(motion, 75, -20, snap)
			pose(motion, "jaw", rot(-35, 0, 0), snap)
			crestUp(motion, 50, snap)
		end
	end
	-- a forked bolt: crest -> apex (above the line, R_BOLT_APEX up) -> impact, jittering each 0.05 s
	local function drawBolt(b, from, to, alpha, width, t, seed)
		if not b then
			return
		end
		local mid = from:Lerp(to, 0.45)
		local floorY = st.floorY or to.Y
		local apex = Vector3.new(mid.X, floorY + R_BOLT_APEX, mid.Z) + Vector3.new(glitch(t, seed), 0, glitch(t, seed + 9)) * 1.6
		b[1](from, apex, alpha, width)
		b[2](apex, to + Vector3.new(glitch(t, seed + 3), 0, glitch(t, seed + 5)) * 1.2, alpha, width)
	end
	addLayer(st, function(t)
		if t < r0 - 0.06 then
			stamp(st, "hopLoad", window(t, st.windupAt, r0))
			return true
		end
		local casterPos = (casterRoot(st) and casterRoot(st).Position) or st.origin or origin
		local tailFade = window(t, tailFade0, tailFade1)
		local best = 0
		local alive = false
		local ghostSeen = 0 -- strongest ghost actually on screen this frame (the hide waits for it)
		local camera = Workspace.CurrentCamera
		for i, f in fires do
			-- the ghost: flickers in just before its fire, then holds (a glitching afterimage) until the tail
			local g = ghosts[i]
			-- fix 10 Dec: the red ghost takes over the frame the bird blinks out (no empty frame between hide and ghost 1);
			-- it arrives solid (no dim flicker) so the hop reads as the bird reappearing at its first spot
			local hopIn = i == 1 and t > r0 + 0.03 and t < f.at - 0.1
			local on = hopIn or t >= f.at - 0.1
			local flick = if hopIn then (if glitch(t, 31) > 0.7 then 0.7 else 1)
				elseif t < f.at - 0.04 then (if glitch(t, i * 13) > 0 then 1 else 0.25)
				else (if glitch(t, i * 17 + 3) > 0.82 then 0.45 else 1)
			local ga = if on then 0.72 * flick * (1 - tailFade) else 0
			if i == 3 and t >= landAt then
				ga *= 0.85 -- the real bird stands just in front of the cyan ghost
			end
			local jit = rightOf(f.pd) * (0.35 * glitch(t, i * 5))
			local gcf = CFrame.lookAlong(f.spot + jit + UP * (if g then g.lift else 0), f.pd)
			ga *= if hopIn then awayFromCamera(f.spot, 5, 4) else awayFromCamera(f.spot, 12, 8) -- never a ghost on the lens
			local shown = if g then (showGhost(st, g, gcf, ga) or 0) elseif slabs and on then ga else 0
			if shown > 0 and camera then
				local _, onScreen = camera:WorldToViewportPoint(f.spot + UP * 3)
				if onScreen then
					ghostSeen = math.max(ghostSeen, shown)
				end
			end
			local crest = if g then gcf * g.crest else f.spot + UP * 12
			if slabs and on then
				local s = slabs[i]
				if s then
					s.Size = Vector3.new(0.5, 6, 0.5)
					s.CFrame = CFrame.lookAlong(f.spot + UP * 3, f.pd)
					s.Transparency = 1 - ga
				end
				crest = f.spot + UP * 6
			end
			if ga > 0.01 then
				best = math.max(best, 14 * ga)
			end
			-- its bolt: the main shot at its own fire, echo shots from the earlier ghosts at each later fire
			local boltA = 1 - window(t, f.at + 0.18, f.at + 0.4)
			if t >= f.at - 0.02 and boltA > 0 then
				drawBolt(f.bolt, crest, f.impact, boltA, 2.4, t, i * 31)
				best = math.max(best, R_BOLT_APEX * boltA)
			else
				drawBolt(f.bolt, crest, f.impact, 0, 2.4, t, i * 31)
			end
			if f.echo then
				local ea = 0
				for k = i + 1, 3 do
					ea = math.max(ea, 0.75 * (if t >= fires[k].at - 0.02 then 1 - window(t, fires[k].at + 0.12, fires[k].at + 0.32) else 0))
				end
				drawBolt(f.echo, crest, fires[3].impact, ea * (1 - tailFade), 1.4, t, i * 47)
			end
			-- spectrum bars: a few short dark-glass panes with cyan tops round the impact, rising as the shot lands
			f.front(t)
			local age = t - f.at
			local fade = window(t, f.at + 0.35, f.at + 0.7)
			for j, b in f.bars do
				local a = math.atan2(f.pd.X, f.pd.Z) + ((j - 0.5) / nBars - 0.5) * 2.6
				local radial = Vector3.new(math.sin(a), 0, math.cos(a))
				local pos = f.impact + radial * (4 + 1.2 * (j % 2))
				local rise = easeOut(clamp01(age / 0.14), 2)
				local hgt = (3.5 + 4.5 * (0.5 + 0.5 * math.sin(j * 1.7 - t * 16 + i))) * rise
				local alpha = if age < 0 then 0 else (1 - fade)
				if blocksView(pos + UP * hgt * 0.5, casterPos) or awayFromCamera(pos, 12, 6) < 0.5 then
					alpha = 0
				end
				local cf = CFrame.fromMatrix(pos, radial:Cross(UP), UP)
				if b.glass then
					if alpha > 0.003 and hgt > 0.2 then
						b.glass:SetSize(Vector3.new(2.2, hgt, 0.4))
						b.glass:PivotTo(cf)
						b.glass:SetTransparency(1 - 0.6 * alpha)
					else
						b.glass:SetTransparency(1)
					end
				end
				if b.top then
					if alpha > 0.003 and hgt > 0.2 then
						b.top:SetSize(Vector3.new(2.3, 0.45, 0.5))
						b.top:PivotTo(cf * CFrame.new(0, hgt, 0))
						b.top:SetTransparency(1 - alpha)
					else
						b.top:SetTransparency(1)
					end
				end
			end
			if not f.fired and t >= f.at then
				f.fired = true
				cue("HopFire", st, f.po)
				zap(st, crest, 14, 0.4, f.tint)
				zap(st, f.impact + UP * 3, 26, 0.45, f.tint)
				staticHaze(st, f.impact + UP * 3, 22, 0.9)
				staticHaze(st, f.spot + UP * 5, 18, 0.8) -- the dark behind the ghost
				if i == 1 then
					burst(st, "Impact", "DustSkirt", { at = CFrame.new(f.impact + UP * 0.3), size = 16, lifetime = 0.6, color = TINT })
				end
				sburst(st, "StaticBurst", { at = cameraFacing(f.spot + UP * 6), size = 12, lifetime = 0.3, color = TINT_STATIC })
			end
			if t < f.at + 0.7 then
				alive = true
			end
		end
		st.hopGhostAlpha = ghostSeen
		stamp(st, "afterimage", best)
		return alive or t < st.tailUntil
	end)
end

-- ── Q set piece: a TV-grey grade, one per client ─────────────────────────────────────────────────────────────
-- Through the shared SkySetPiece arbiter: it captures the base once for every overlapping sky cast and restores it
-- when the last one ends. The grade desaturates and darkens toward TV grey; the cyan lives in the ring edges.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.25, fullAt = st.windupAt + 0.8, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("L11") or nil
	if not piece then
		return nil
	end
	sk.piece = piece
	if piece:Base("Atmosphere", "Color") ~= nil then
		local function base(key)
			return piece:Base("Atmosphere", key)
		end
		sk.atmo = { Color = base("Color"), Decay = base("Decay"), Haze = base("Haze"), Glare = base("Glare"),
			Density = base("Density") }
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
	local near = 1 - clamp01((d - 130) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- TV grade: the picture drains toward grey and gains contrast, a touch of cyan in the tint; a grey-black atmosphere
	-- closes in a little (never thick: far lines must still read past ~25 studs). The cyan identity stays in the ring
	-- edges and the tower beacon, so the sky itself never turns cyan.
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.55 * amount, Brightness = (if sk.reduced then -0.05 else -0.1) * amount,
			Contrast = 0.16 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(226, 240, 246), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(60, 66, 74), amount),
			Decay = a.Decay:Lerp(Color3.fromRGB(28, 34, 42), amount),
			Haze = a.Haze + (1.0 - a.Haze) * amount,
			Glare = a.Glare + (0 - a.Glare) * amount,
			Density = a.Density + (math.max(a.Density, 0.28) - a.Density) * amount,
		} or nil,
	})
end

-- Q · Wideband (NOVA, D-XL centred 28 ahead, MULTI: eight rings at 0, 0.25, ... 1.75 s; the eighth stuns). Framing
-- (Author decision, PROGRESS Decisions): the gate camera sits 22 behind the caster, so the tower cannot stand behind the
-- caster; it stands on the field's far rim, right of the centre (centre + forward 34 + right 16, ~87 studs from the
-- follow camera), 55 tall, three-quarter on to the camera; its top clips the frame at the default camera (never
-- shrunk). Its rings pour off the top as halos, drop to the floor while widening and run out across the field as
-- faceted walls 30 tall (grey-black static panes with a cyan leading edge). Identity frame: part 6 (+0.1 s), the tower
-- with three rings crossing the field and the picture half broken.
local Q_TOWER = 55 -- studs: the tower (Q 45+)
local Q_WALL = 30 -- studs: each ring wall
local Q_TOWER_AHEAD, Q_TOWER_RIGHT = 16, 10 -- from the field centre (rework r1: ~67 from the gate camera, whole width in frame; was 14, 24: clipped at the right edge)
local Q_RING_SPEED, Q_RING_LIFE = 100, 0.85 -- studs per second, seconds

function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local p1 = partsFp[1] or {}
	local _, dir, right = frameOf(st)
	local center = typeof(p1.origin) == "Vector3" and p1.origin or (typeof(fp.origin) == "Vector3" and fp.origin) or (st.origin or Vector3.zero)
	local fieldR = p1.radius or 40
	local reduced = st.quality == "Reduced"
	local w0, r0 = st.windupAt, st.releaseAt
	local at = {}
	for i = 1, 8 do
		at[i] = partAt(st, i)
	end
	local lastAt = at[8]
	local identityAt = at[6] + 0.1
	local base = center + dir * Q_TOWER_AHEAD + right * Q_TOWER_RIGHT
	local sky = acquireSky(st, center)
	if sky then
		sky.startAt = math.max(sky.startAt, w0 + 0.3)
		sky.fullAt = math.max(sky.fullAt, identityAt) -- the grade is deepest at the identity frame (J7), not at release
	end
	local toCam = towardCamera(base)
	-- the tower's local frame: a corner toward the camera, so two lattice faces read (three-quarter)
	local fx = CFrame.fromAxisAngle(UP, rad(45)):VectorToWorldSpace(toCam)
	local fz = fx:Cross(UP).Unit
	local W0, W1, TOP = 6.5, 1.3, Q_TOWER - 9 -- half-width at the floor, at the lattice top; lattice top height

	-- ── The tower ──
	local legs, frosts, braces, ghosts = {}, {}, {}, {}
	local corners = { { 1, 1 }, { 1, -1 }, { -1, -1 }, { -1, 1 } }
	-- soft-hero retrofit G04: the lattice is a stack of kit Truss segments, each as wide as the frame at its middle
	local truss = nil
	if MeshKit and MeshKit.Get("Truss") then
		truss = {}
		for i = 1, (if reduced then 4 else 8) do
			local h = mesh(st, "Truss", { material = Enum.Material.SmoothPlastic, color = IRON, outline = false, size = Vector3.one, cframe = PARK })
			if not h then
				for _, got in truss do
					free(st, got)
				end
				truss = nil
				break
			end
			truss[i] = h
		end
	end
	for k = 1, 4 do
		legs[k] = if truss then nil else own(st, "Block", IRON, Enum.Material.SmoothPlastic, Vector3.one)
		if not reduced then
			frosts[k] = own(st, "Block", FROST, NEON, Vector3.one, "line") -- lit frost edges: the lattice reads through the grade
		end
	end
	-- the two faces toward the camera: between corners whose outward normals face it
	local faces = {}
	for k = 1, 4 do
		local a, b = corners[k], corners[k % 4 + 1]
		local nrm = (fx * (a[1] + b[1]) + fz * (a[2] + b[2])).Unit
		if nrm:Dot(toCam) > 0 then
			table.insert(faces, { a = a, b = b })
		end
	end
	local levels = if reduced then 2 else 4
	for _, face in (if truss then {} else faces) do
		for l = 1, levels do
			for d = 1, 2 do
				table.insert(braces, { face = face, level = l, diag = d, part = own(st, "Block", FROST, Enum.Material.SmoothPlastic, Vector3.one) })
			end
		end
	end
	local platforms = {}
	if not reduced then
		for i, h in { 18, 33 } do
			platforms[i] = { h = h, part = own(st, "Block", IRON, Enum.Material.SmoothPlastic, Vector3.one, "plate") }
		end
	end
	local mast = own(st, "Block", FROST, Enum.Material.SmoothPlastic, Vector3.one, "truss")
	local beacon = own(st, "Ball", EDGE, NEON, Vector3.one, "orb")
	local beaconCore = if not reduced then own(st, "Ball", WHITE, NEON, Vector3.one, "bead") else nil
	if not reduced then
		-- red/blue colour-split ghosts of the two camera-side legs
		for _, k in { 1, 2 } do
			table.insert(ghosts, { leg = k, side = 1, part = own(st, "Block", RED, NEON, Vector3.one, "line") })
			table.insert(ghosts, { leg = k, side = -1, part = own(st, "Block", BLUE, NEON, Vector3.one, "line") })
		end
	end
	local light = castLight(st, EDGE, 40)

	local function corner(c, y, g)
		local w = W0 + (W1 - W0) * (y / TOP)
		return base + fx * (c[1] * w) + fz * (c[2] * w) + UP * (y * g)
	end
	local function block(p, a, b, thick, alpha)
		if not p then
			return
		end
		local v = b - a
		if alpha <= 0.003 or v.Magnitude < 0.05 then
			p.Transparency = 1
			return
		end
		p.Size = Vector3.new(thick, thick, v.Magnitude)
		p.CFrame = CFrame.lookAlong((a + b) * 0.5, v.Unit)
		p.Transparency = 1 - alpha
	end

	-- ── The field: grey-black static tiles (flat panes) and a cyan edge band at the D-XL edge (law 10) ──
	local tiles = {}
	local nIn, nOut = if reduced then 3 else 6, if reduced then 5 else 8
	for _, ring in { { n = nIn, r0 = 0, r1 = fieldR * 0.5 }, { n = nOut, r0 = fieldR * 0.5, r1 = fieldR * 0.97 } } do
		for i = 1, ring.n do
			local a = (i - 0.5) / ring.n * 2 * math.pi
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local depth = ring.r1 - ring.r0
			local width = 2 * ring.r1 * math.sin(math.pi / ring.n) * 1.02
			local mid = center + radial * ((ring.r0 + ring.r1) * 0.5)
			local h = mesh(st, "GlassPane", { material = Enum.Material.SmoothPlastic, color = FLOOR, outline = false, size = Vector3.one, cframe = PARK })
			if h then
				table.insert(tiles, { h = h, mid = mid, reach = math.sqrt((depth * 0.5) ^ 2 + (width * 0.5) ^ 2),
					size = Vector3.new(width, depth, 0.1), cf = CFrame.fromMatrix(mid + UP * 0.06 - radial * depth * 0.5, radial:Cross(UP), radial) })
			end
		end
	end
	local nBand = if reduced then 10 else 16
	local band = {}
	for i = 1, nBand do
		band[i] = mesh(st, "GlassPane", { material = NEON, color = CYAN, outline = false, size = Vector3.one, cframe = PARK })
	end

	-- ── The rings: a pool of faceted walls (GlassPane panes + own Neon top edges) ──
	local nSeg = if reduced then 8 else 12
	local life = if reduced then 0.72 else Q_RING_LIFE
	local pour = 0.22
	local pool = {}
	for s = 1, (if reduced then 3 else 4) do
		local set = { panes = {}, edges = {} }
		for i = 1, nSeg do
			set.panes[i] = mesh(st, "GlassPane", { material = Enum.Material.SmoothPlastic, color = STATIC, outline = false, size = Vector3.one, cframe = PARK })
			set.edges[i] = mesh(st, "GlassPane", { material = NEON, color = EDGE, outline = false, size = Vector3.one, cframe = PARK }) -- a kit pane, not a plain Block (rework r1)
		end
		pool[s] = set
	end
	local rings = {}
	for k = 1, 8 do
		rings[k] = { born = at[k] - pour, set = pool[(k - 1) % #pool + 1], k = k }
	end
	-- scan lines across the far field (count grows with the break-up)
	local scan = {}
	for i = 1, (if reduced then 2 else 8) do
		scan[i] = own(st, "Block", if i % 2 == 0 then WHITE else EDGE, NEON, Vector3.one, "line")
	end
	-- the eighth ring's two frames of static (owner's own manual cast, Full, Reduce flashes off)
	local flashOk = not reduced and st.kind == "avatar" and st.userId == player.UserId and not (Director and Director.ReduceFlashes and Director.ReduceFlashes())
	local flashPart = if flashOk then own(st, "Block", Color3.fromRGB(88, 94, 102), Enum.Material.SmoothPlastic, Vector3.one) else nil

	st.perform = function(t, motion)
		local load = smooth(window(t, w0, w0 + 0.4))
		local hold = 1 - smooth(window(t, lastAt + 0.4, st.tailUntil - 0.2))
		local shake = 0
		for k = 1, 8 do
			shake = math.max(shake, 1 - window(t, at[k], at[k] + 0.12))
		end
		crestUp(motion, 80, load * hold)
		wingsOpen(motion, 60 + 8 * shake * math.sin(t * 60), -20, load * hold)
		brace(motion, load * hold, 0.4)
		pose(motion, "tail", rot(25, 0, 0), load * hold)
		pose(motion, "jaw", rot(-40, 0, 0), smooth(window(t, lastAt - 0.1, lastAt)) * hold)
	end

	-- Wind-up and the tower: it builds upward from the floor (a scan of construction), the beacon blinks, then holds;
	-- after the eighth ring the beacon flares white and the tower dissolves into static.
	addLayer(st, function(t)
		local g = easeOut(window(t, w0 + 0.1, r0 - 0.05), 1.8)
		local dissolve = window(t, lastAt + 0.35, st.tailUntil - 0.25)
		local alpha = (if g > 0.01 then 1 else 0) * (1 - dissolve)
		local b = clamp01((t - (at[1] - 0.25)) / (lastAt - at[1] + 0.25)) -- break-up 0..1 across the rings
		if t > lastAt + 0.05 then
			b = 0 -- the picture clears after the static
		end
		if truss then
			local n = #truss
			for i, h in truss do
				local y0, y1 = (i - 1) / n * TOP, i / n * TOP
				local w = W0 + (W1 - W0) * ((y0 + y1) * 0.5 / TOP)
				local hgt = (y1 - y0) * g
				if alpha > 0.003 and hgt > 0.05 then
					local tear = fz * (b * 1.2 * glitch(t, i * 13)) * (if glitch(t, i * 29) > 0.5 then 1 else 0)
					h:SetSize(Vector3.new(2.4 * w, hgt * 1.02, 2.4 * w)) -- the legs sit 0.83 of the half-width in: the corners on the frame
					h:PivotTo(CFrame.fromMatrix(base + UP * (y0 * g) + tear, fx, UP))
					h:SetTransparency(1 - alpha)
				else
					h:SetTransparency(1)
				end
			end
		end
		for k, c in ipairs(corners) do
			local a0, a1 = corner(c, 0, g), corner(c, TOP, g)
			local tear = fz * (b * 1.2 * glitch(t, k * 13)) * (if glitch(t, k * 29) > 0.5 then 1 else 0)
			block(legs[k], a0 + tear, a1 + tear, 1.2, alpha)
			if frosts[k] then
				local out = (fx * c[1] + fz * c[2]).Unit * 0.55
				block(frosts[k], a0 + out + tear, a1 + out * 0.4 + tear, 0.5, alpha)
			end
		end
		for _, br in braces do
			local h0 = (br.level - 1) / levels * TOP
			local h1 = br.level / levels * TOP
			local a = if br.diag == 1 then corner(br.face.a, h0, g) else corner(br.face.b, h0, g)
			local c2 = if br.diag == 1 then corner(br.face.b, h1, g) else corner(br.face.a, h1, g)
			block(br.part, a, c2, 0.45, alpha)
		end
		for _, pl in platforms do
			local w = W0 + (W1 - W0) * (pl.h / TOP)
			if pl.part then
				pl.part.Size = Vector3.new(2 * w + 1.4, 0.6, 2 * w + 1.4)
				pl.part.CFrame = CFrame.fromMatrix(base + UP * (pl.h * g), fx, UP)
				pl.part.Transparency = 1 - alpha
			end
		end
		local topPos = base + UP * (Q_TOWER * g)
		block(mast, base + UP * (TOP * g), topPos, 0.7, alpha)
		local blink = 0.5 + 0.5 * math.sin((t - w0) * 18)
		local flare = smooth(window(t, lastAt + 0.05, lastAt + 0.2)) * (1 - window(t, lastAt + 0.4, lastAt + 0.9))
		if beacon then
			beacon.Size = Vector3.one * (2.4 + 1.2 * blink + 5 * flare)
			beacon.CFrame = CFrame.new(topPos)
			beacon.Transparency = 1 - alpha * (0.6 + 0.4 * blink)
		end
		if beaconCore then
			beaconCore.Size = Vector3.one * (1.1 + 3 * flare)
			beaconCore.CFrame = CFrame.new(topPos)
			beaconCore.Transparency = 1 - alpha
		end
		for _, gh in ghosts do
			local c = corners[gh.leg]
			local off = fz * gh.side * (0.3 + 1.5 * b) + fx * gh.side * 0.2
			block(gh.part, corner(c, 0, g) + off, corner(c, TOP, g) + off, 0.35, if b > 0.05 then alpha * 0.85 else 0)
		end
		moveLight(light, topPos, (1.2 + 2.5 * flare) * alpha)
		stamp(st, "tower", Q_TOWER * g * alpha)
		stamp(st, "breakUp", b)
		if t >= w0 + 0.1 and not st.rising then
			st.rising = true
			cue("TowerRise", st, base)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(base + UP * 0.3), size = 24, lifetime = 0.9, color = TINT })
		end
		if t >= lastAt + 0.35 and not st.dissolved then
			st.dissolved = true
			staticHaze(st, base + UP * 18, 60, 1.4)
			sburst(st, "StaticBurst", { at = cameraFacing(base + UP * 26), size = 50, lifetime = 0.5, color = TINT_STATIC })
		end
		return t < st.tailUntil
	end)

	-- The field tint and the edge band: in place from the wind-up (law 10), deepest at the identity frame.
	addLayer(st, function(t)
		local on = smooth(window(t, w0 + 0.3, r0))
		local off = window(t, st.tailUntil - 0.7, st.tailUntil)
		local deep = 0.25 + 0.3 * smooth(window(t, r0, identityAt)) -- a tint, never an opaque black floor
		local tintA = on * (1 - off) * deep
		for _, tile in tiles do
			-- Warnings win: a tile steps aside while a live warning reaches it.
			local clear = true
			if tintA > 0.003 then
				for _, w in liveWarnings do
					local o = w.Parent and w:GetAttribute("WarningOrigin")
					if typeof(o) == "Vector3" then
						local reach = (w:GetAttribute("WarningRadius") or 0) + (w:GetAttribute("WarningLength") or 0)
						if flat(o - tile.mid).Magnitude < tile.reach + reach + 1 then
							clear = false
							break
						end
					end
				end
			end
			tile.h:SetSize(tile.size)
			tile.h:PivotTo(tile.cf)
			tile.h:SetTransparency(if clear then 1 - tintA else 1)
		end
		stamp(st, "fieldTint", fieldR * tintA)
		local edgeA = on * (1 - off)
		local chord = 2 * fieldR * math.sin(math.pi / nBand) * 1.04
		for i, h in band do
			if h then
				local a = (i - 0.5) / nBand * 2 * math.pi
				local radial = Vector3.new(math.cos(a), 0, math.sin(a))
				local pos = center + radial * (fieldR - 0.6) + UP * 0.1
				h:SetSize(Vector3.new(chord, 1.2, 0.12))
				h:PivotTo(CFrame.fromMatrix(pos - radial * 0.6, radial:Cross(UP), radial))
				h:SetTransparency(1 - 0.75 * edgeA)
			end
		end
		stamp(st, "fieldEdge", fieldR * edgeA)
		return t < st.tailUntil
	end)

	-- The rings, the scan lines, the static frames and the eighth ring's flash.
	local nextStatic = at[1]
	addLayer(st, function(t)
		local casterPos = (casterRoot(st) and casterRoot(st).Position) or st.origin or center
		local clearAll = window(t, lastAt + 0.06, lastAt + 0.25) -- phase 2: everything drops after the static
		local best = 0
		local owners = {}
		for _, rg in rings do
			local age = t - rg.born
			if age >= 0 and age < life then
				owners[rg.set] = rg -- the newest live ring owns its pool set
			end
		end
		for _, set in pool do
			local rg = owners[set]
			if not rg then
				for i = 1, nSeg do
					if set.panes[i] then
						set.panes[i]:SetTransparency(1)
					end
					if set.edges[i] then
						set.edges[i]:SetTransparency(1)
					end
				end
			else
				local age = t - rg.born
				local b = rg.k / 8
				local p = easeOut(clamp01(age / pour), 1.6)
				local radius = if age < pour then 3 + 20 * p else 23 + Q_RING_SPEED * (age - pour)
				local bottom = Q_TOWER * (1 - p) ^ 2
				local height = 3 + (Q_WALL - 3) * p
				local fade = window(age, life - 0.2, life)
				local alpha = (1 - fade) * (1 - clearAll)
				local chord = 2 * radius * math.sin(math.pi / nSeg) * 1.02
				local spin = rg.k * 0.37
				for i = 1, nSeg do
					local a = (i - 0.5) / nSeg * 2 * math.pi + spin
					local radial = Vector3.new(math.cos(a), 0, math.sin(a))
					local tangent = radial:Cross(UP)
					local tearOn = glitch(t, rg.k * 41 + i) > 1 - 1.4 * b
					local shove = tangent * (if tearOn then 3.0 * b * glitch(t, rg.k * 7 + i * 3) else 0)
					local foot = base + radial * radius + UP * bottom + shove
					local mid = foot + UP * (height * 0.5)
					local segA = alpha * awayFromCamera(mid, 34, 20) * (1 - window(radius, 40, 56)) -- rings cross the field and die before they reach round the camera (r ~48 = the caster)
					if blocksView(mid, casterPos) or (tearOn and glitch(t, i * 5 + rg.k) > 0.75) then
						segA = 0
					end
					local pane, edge = set.panes[i], set.edges[i]
					if pane then
						if segA > 0.003 then
							pane:SetSize(Vector3.new(chord, height, 0.6))
							pane:PivotTo(CFrame.fromMatrix(foot, tangent, UP))
							pane:SetTransparency(1 - 0.42 * segA) -- dark glass: the tower and field read through it
						else
							pane:SetTransparency(1)
						end
					end
					if edge then
						if segA > 0.003 then
							edge:SetSize(Vector3.new(chord, 1.6, 1.2))
							edge:PivotTo(CFrame.fromMatrix(foot + UP * (height - 0.5), tangent, UP))
							edge:SetTransparency(1 - segA)
							edge:SetColor(WHITE:Lerp(EDGE, clamp01((age - 0.15) / 0.5))) -- poured white-hot off the top, cooling to signal cyan
						else
							edge:SetTransparency(1)
						end
					end
				end
				best = math.max(best, (bottom + height) * alpha)
			end
		end
		stamp(st, "rings", best)
		-- ring births: the broadcast pours off the top
		for _, rg in rings do
			if t >= rg.born and not rg.fired then
				rg.fired = true
				if not reduced or rg.k % 2 == 1 then
					sburst(st, "TowerBroadcast", { at = cameraFacing(base + UP * (Q_TOWER - 4)), size = 90, lifetime = 0.8, color = TINT_EDGE })
				end
				cue("Ring", st, base)
			end
		end
		-- scan lines drift down across the far field; more with every ring
		local b = if t > lastAt + 0.05 then 0 else clamp01((t - (at[1] - 0.25)) / (lastAt - at[1] + 0.25))
		local nScan = math.floor(#scan * b + 0.5)
		local scanCentre = center - toCam * 6
		local across = Vector3.new(-toCam.Z, 0, toCam.X)
		for i, s in scan do
			if s then
				if i <= nScan and t >= at[1] - 0.25 then
					local y = 34 - ((t * 22 + i * 37 / #scan * 3) % 34)
					s.Size = Vector3.new(fieldR * 1.6, if i % 2 == 0 then 0.45 else 0.3, 0.3)
					s.CFrame = CFrame.lookAlong(scanCentre + UP * y + across * (glitch(t, i) * 2 * b), toCam) * CFrame.Angles(0, math.pi / 2, 0)
					s.Transparency = 0.5 + 0.3 * math.abs(glitch(t, i * 3))
				else
					s.Transparency = 1
				end
			end
		end
		stamp(st, "scanLines", nScan)
		-- static frames over the field
		if t >= nextStatic and t < lastAt then
			nextStatic = t + (if reduced then 0.24 else 0.12)
			local count = if reduced then (if b > 0.5 then 1 else 0) else math.floor(1 + 2 * b)
			for j = 1, count do
				local a = hash(t * 13 + j) * 2 * math.pi
				local r = fieldR * 0.8 * math.sqrt(hash(t * 7 + j * 3))
				local pos = center + Vector3.new(math.cos(a), 0, math.sin(a)) * r + UP * (4 + 10 * hash(t * 3 + j))
				if awayFromCamera(pos, 18, 10) > 0.5 and not blocksView(pos, casterPos) then
					sburst(st, "StaticBurst", { at = cameraFacing(pos), size = 18 + 12 * b, lifetime = 0.25, color = TINT_STATIC })
				end
			end
		end
		-- the eighth ring: two frames of static over the whole picture (a flash: owner's manual cast at Full with
		-- Reduce flashes off), else a burst of static across the field in world space
		if flashPart then
			local camera = Workspace.CurrentCamera
			if camera and t >= lastAt and t < lastAt + 0.034 then
				flashPart.Size = Vector3.new(12, 8, 0.05)
				flashPart.CFrame = camera.CFrame * CFrame.new(0, 0, -1.2)
				flashPart.Transparency = 0.3
				stamp(st, "staticFlash", 1)
			else
				flashPart.Transparency = 1
			end
		end
		if t >= lastAt and not st.staticked then
			st.staticked = true
			cue("StaticOut", st, center)
			local n = if reduced then 2 else 5
			for j = 1, n do
				local a = (j - 0.5) / n * 2 * math.pi
				local pos = center + Vector3.new(math.cos(a), 0, math.sin(a)) * fieldR * 0.55 + UP * 8
				if awayFromCamera(pos, 18, 10) > 0.5 then
					sburst(st, "StaticBurst", { at = cameraFacing(pos), size = 45, lifetime = 0.35, color = TINT_STATIC })
				end
			end
			if flashPart then
				local camera = Workspace.CurrentCamera
				if camera then
					sburst(st, "StaticBurst", { at = camera.CFrame * CFrame.new(0, 0, -3), size = 10, lifetime = 0.06, color = TINT_STATIC })
				end
			end
			staticHaze(st, center + UP * 6, 80, 1.6)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = fieldR * 2, lifetime = 0.9, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- ── Event handling ───────────────────────────────────────────────────────────────────────────────
local recent = {}
L11.Recent = recent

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
	st.scramble = scrambleOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L11] " .. tostring(err))
		end
	end
	-- Interference: static on every enemy this cast hits, arcs to Open channel's marked enemies, antenna icons (F).
	local ok, err = pcall(hookLayer, st)
	if not ok then
		noteError(err)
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
		for id in icons do
			dropIcon(id)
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
		L11.Stats.poseMicros += us
		L11.Stats.poseFrames += 1
		L11.Stats.poseMaxMicros = math.max(L11.Stats.poseMaxMicros, us)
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
	if not L11.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
	-- Antenna icons (Open channel's Marks) live outside any cast and follow their enemies.
	local okIcons, errIcons = pcall(stepIcons, now)
	if not okIcons then
		noteError(errIcons)
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L11.Start()
	if started then
		return
	end
	started = true
	L11.connections = {}
	RunService:BindToRenderStep("L11SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L11.stopped then
			return
		end
		L11.connections[#L11.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" },
			{ "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" } }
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

function L11.Debug()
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
	return { stats = stats, pose = L11.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L11 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L11.WaitFreeze(slot, field, offset, kind, timeout)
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
		L11.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L11.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L11.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L11.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L11.Thaw()
	L11.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L11.Stop()
	L11.stopped = true
	RunService:UnbindFromRenderStep("L11SpeciesLayers")
	for _, c in L11.connections or {} do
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

function L11.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L11.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L11StudioBridge")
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

function L11.LayerLog(castId)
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
function L11.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L11 atlas bodies with a full cast pose (the re-pose is per L11 body only).
function L11.Bench(n, frames)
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

L11.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L11StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L11StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L11[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L11.Start()

return L11
