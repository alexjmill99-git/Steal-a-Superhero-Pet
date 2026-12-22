--!nonstrict
-- L09 Bigtop species layers for the pet ability overhaul (Phase 4 batch 5, claude-ability-l09-1203).
--
-- Kit: Shared.Pets.AbilityKits.L09 (roster-4 "L09 Bigtop": gag props, Tier 2, Rapid, circus red, yellow and white). This
-- module draws what is specific to the species on top of the Cast Director's shared spectacle stack: the four M1 props
-- (a giant flipper slap, a custard pie, a bicycle horn's ring wave, a striped ball bounced off the nose), the 26-long
-- big top mallet with its high striker (E), the circus cannon and the confetti cut line (F), the jack-in-the-box with
-- its 20-tall boxing glove on a spring (R) and the Greatest show (Q: a cutaway striped big top 55 tall over the field,
-- swinging spotlights, five waves of falling props, the seal on a unicycle on the high wire juggling bombs, and the
-- giant weight with its face), plus the Gags hook (a star pip per gag over an enemy and circling stars at the daze, from
-- the server's `stage` Mark targets, key "Gags"). Hero meshes come from VfxMeshPool, plain parts from a small own pool,
-- the Niagara layers play through AbilityFlipbookPlayer (shared Energy/Impact bakes plus the species bakes in
-- Shared.Vfx.L09BigtopNiagara, registered as AbilityLibrary.Bigtop), and the pet performance re-poses the AtlasPetRig
-- harbor seal. The avatar's body belongs to the universal cast clip (AvatarCastAnimator); L09 holds its props on the
-- avatar's hand there, and at the flipper tips (FinL/FinR, cached once per rig) on a pet cast.
--
-- Gated: nothing runs unless ReplicatedStorage.AbilityOverhaul == true, and only for CastFX events of casts whose
-- CastAccepted carried abilityKit.kitId == "L09" (the Gags Mark targets are read only for those casts). It listens to
-- EchowingNet.CastFX itself; the Cast Director loads it from controllers/AbilitySpecies. Plumbing from the batch 4 atlas
-- template (S50 lineage) with the J3 Reduced fix and S30's probe-plan law 11 (G16).
--
-- Clocks: every layer is timed from the server events (windupAt, releaseAt, contactAt, parts[].at, tailUntil) on
-- CastDirector.Clock(castId), so hit-stop pauses these layers with the rest of the cast; casts end on the cast clock.
-- Ownership in motion: the held props (flipper, pie, horn, the mallet before its swing, the box before its throw) follow
-- the avatar's hand or the pet's flipper tip every frame; the thrown pie and box, the ball, the cannon, the released
-- mallet, the glove, the tent, the wire, the props and the weight stay at their server positions.
--
-- Performance: keyed by anatomical channel through CHANNEL (channel -> atlas group), so a rebuilt rig is a map edit.
-- Studio entry: L09.Debug(), L09.WaitFreeze(...), L09.FreezeAt(...), L09.Thaw(), L09.LayerLog(), L09.Bench(n, frames),
-- L09.Stats (poseMicros / poseFrames / poseMaxMicros), L09.Gags (live gag pips per enemy).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local L09 = {}

local KIT_ID = "L09"
local LIB = "Bigtop" -- species Niagara library (L09BigtopNiagara, registered at module start)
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
local Soft = optional(controllers, "AbilitySoftVolume")
local Flip = optional(controllers, "AbilityFlipbookPlayer")
local Ground = optional(controllers, "GroundReaction")
local Rig = optional(controllers, "AbilityRigDouble") -- legacy-29 p3: the F and Q seals are copies of the live companion
local SharedFolder = ReplicatedStorage:WaitForChild("Shared")
local Vfx = SharedFolder:FindFirstChild("Vfx")
local Species = nil -- the species bakes (L09BigtopNiagara), registered as AbilityLibrary.Bigtop
do
	local libModule = Vfx and Vfx:FindFirstChild("AbilityLibrary")
	local mine = Vfx and Vfx:FindFirstChild("L09BigtopNiagara")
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
local CORE = Color3.fromRGB(255, 250, 236) -- kit core: white-hot cream (contact cores, the POW)
local RED = Color3.fromRGB(186, 26, 34) -- kit saturated: circus red (floor-safe, J8)
local DARK = Color3.fromRGB(72, 26, 24) -- kit dark: deep red-brown tent shadow (alpha haze, outline shells); not near-black
local YELLOW = Color3.fromRGB(255, 198, 36) -- kit complement: circus yellow (trim, bands, spring, bell)
local STRIPE = Color3.fromRGB(240, 234, 222) -- the white stripe of the canvas and the props
local CUSTARD = Color3.fromRGB(255, 232, 160) -- pie cream
local IRON = Color3.fromRGB(74, 52, 50) -- anvils, the weight, bowling balls (iron in the palette's red-brown)
local SEAL = Color3.fromRGB(96, 119, 139) -- the seal stand-in (seal recipe base 60778B)
local SEAL_DARK = Color3.fromRGB(62, 89, 116) -- seal recipe dark 3E5974
local SCUFF = Color3.fromRGB(110, 40, 34) -- floor scuffs and craters (palette dark, never a bright disc)
local FLAME = RED -- own() default colour (keep part)
local TINT = { emissive = RED, core = CORE, dark = DARK }
local TINT_YELLOW = { emissive = YELLOW, core = CORE, dark = DARK }
local TINT_CREAM = { emissive = CUSTARD, core = CORE, dark = DARK }
local TINT_FLOOR = { emissive = Color3.fromRGB(120, 40, 30), core = Color3.fromRGB(96, 48, 36), dark = DARK }
local SPECIES_EFFECTS = { "ConfettiBurst", "CustardSplat", "BonkStars", "BombBlast", "DizzyStars", "ConfettiRain" } -- L09 Niagara systems (take t01)

local casts = {} -- castId -> state
local stats = { accepted = 0, ignored = 0, frames = 0, errors = 0, lastError = nil, meshDenied = 0, ownDenied = 0, recent = {},
	law11Faded = 0, rebirths = 0 }
L09.Stats = { poseMicros = 0, poseFrames = 0, poseMaxMicros = 0 }
local function noteError(err)
	stats.errors += 1
	stats.lastError = tostring(err)
	table.insert(stats.recent, tostring(err))
	if #stats.recent > 8 then
		table.remove(stats.recent, 1)
	end
end
local started = false
-- ── Audio envelope hooks (no sounds yet; L09/deliver/audio-cues.md lists the cues) ──────────────────────────────
local audioHook = nil
local function cue(name, st, position)
	if audioHook then
		pcall(audioHook, name, { castId = st and st.castId, slot = st and st.slot, beat = st and st.beat, position = position, kind = st and st.kind })
	end
end

function L09.SetAudioHook(fn)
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

-- A species bake from the species library (L09BigtopNiagara). No shared stand-in: a layer without its sheet is left out.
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
		beamHolder.Name = "L09BeamAnchors"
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
	fxFolder = Workspace:FindFirstChild("L09Fx")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "L09Fx"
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
	p:SetAttribute("L09Shape", shape)
	p.CFrame = PARK
	p.Parent = getFolder()
	return p
end

local function releaseOwn(p)
	if not p then
		return
	end
	p.CFrame = PARK
	p.Transparency = 1
	local list = ownFree[p:GetAttribute("L09Shape") or "Block"]
	if list and #list < 400 then
		table.insert(list, p)
	else
		p:Destroy()
	end
end

-- own(st, shape, color, material, size): a part for this cast, released at End.
local function own(st, shape, color, material, size)
	local cap = OWN_CAP[st.quality] or OWN_CAP.Full
	if st.ownCount >= cap then
		stats.ownDenied += 1
		return nil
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
	-- batch 5 law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	if bottomOf(part) >= floorY + LAW11_LOW then
		return 1
	end
	local cf, sz = part.CFrame, part.Size * 0.5
	local f = law11Factor(part.Position, floorY)
	if f >= 1 then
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

-- ── G02 soft-hero retrofit: brick blocks carry the F4 StudTile texture (a Texture child clears the plain-primitive gate)
-- The texture is opaque and ignores Part.Transparency, so every transparency write syncs it.
local STUD_TILE = "rbxassetid://87617840836162" -- F4 chunk B StudTile (4 studs per tile = 1-stud pitch)
local TEX_FACES = { Enum.NormalId.Top, Enum.NormalId.Bottom, Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }
local texOf = setmetatable({}, { __mode = "k" })

local function syncTex(p)
	local list = texOf[p]
	if not list then
		return
	end
	local want = 1 - (1 - p.Transparency) * (1 - list.base)
	for i = 1, #list do
		if list[i].Transparency ~= want then
			list[i].Transparency = want
		end
	end
end

-- Neon blocks keep their glow: the studs sit over them at 0.55 opacity.
local function studs(p, color, neon)
	local list = texOf[p]
	if not list then
		list = {}
		for _, face in TEX_FACES do
			local tx = Instance.new("Texture")
			tx.Name = "L09Studs"
			tx.Texture = STUD_TILE
			tx.Face = face
			tx.StudsPerTileU, tx.StudsPerTileV = 4, 4
			tx.Parent = p
			table.insert(list, tx)
		end
		texOf[p] = list
	end
	list.base = if neon then 0.45 else 0
	for i = 1, #list do
		list[i].Color3 = color
	end
	syncTex(p)
end

local function unstud(p)
	local list = texOf[p]
	if list then
		for i = 1, #list do
			list[i]:Destroy()
		end
		texOf[p] = nil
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
	syncTex(part)
end

local function law11Pass(st)
	local floorY = st.floorY or 0
	for h in st.meshes do
		law11Handle(h, floorY)
	end
	for _, part in st.own do
		law11Part(part, floorY)
	end
	for _, db in st.doubles or {} do
		for _, e in db.d.parts do
			law11Part(e.part, floorY)
		end
	end
end
-- ── Phase 5 fix (legacy-29, 11 Dec): the camera never sits in or behind a species part ─────────────────────────
-- Crowd pass: effect parts that reached the follow camera filled the screen and hid every enemy warning (law 11 fades
-- only parts inside a warning's column). Each frame, after the law 11 pass, a drawn part whose box comes within CAM_NEAR
-- studs of the camera is hidden on this client (LocalTransparencyModifier, ramped over CAM_RAMP studs), and a part at
-- least CAM_BIG across whose box cuts the sight line from the camera to the local player's head keeps 1 - CAM_BETWEEN
-- of its opacity. The modifier is client-only and multiplies with Transparency, so law 11 and every element's own
-- fade are untouched. It is cleared on every part this module stops drawing (camClear at release, camSweep for the
-- rest), so a pooled mesh goes back to the pool clean.
local CAM_NEAR, CAM_RAMP, CAM_BIG, CAM_BETWEEN = 3, 4, 3, 0.8
local camSet = {} -- part -> the modifier this module wrote
local camSeen = {}
local camPos, camFocus

local function camRefresh()
	local cam = Workspace.CurrentCamera
	camPos = cam and cam.CFrame.Position or nil
	local lp = Players.LocalPlayer
	local char = lp and lp.Character
	local head = char and char:FindFirstChild("Head")
	camFocus = if head and head:IsA("BasePart") then head.Position elseif cam then cam.Focus.Position else nil
	table.clear(camSeen)
end

local function camWant(part)
	if not camPos or part.Transparency >= 0.99 then
		return 0
	end
	local cf, half = part.CFrame, part.Size * 0.5
	local c = cf:PointToObjectSpace(camPos)
	local dx = math.max(math.abs(c.X) - half.X, 0)
	local dy = math.max(math.abs(c.Y) - half.Y, 0)
	local dz = math.max(math.abs(c.Z) - half.Z, 0)
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	if d < CAM_NEAR + CAM_RAMP then
		return math.clamp((CAM_NEAR + CAM_RAMP - d) / CAM_RAMP, 0, 1)
	end
	if not camFocus or math.max(half.X, half.Y, half.Z) * 2 < CAM_BIG then
		return 0
	end
	local f = cf:PointToObjectSpace(camFocus)
	if math.abs(f.X) <= half.X and math.abs(f.Y) <= half.Y and math.abs(f.Z) <= half.Z then
		return 0 -- the player stands inside the part's box (floor art or a shell round them): the near test only
	end
	-- slab test: does the segment camera -> head cross the box?
	local t0, t1 = 0, 1
	local dir = f - c
	for i = 1, 3 do
		local o = if i == 1 then c.X elseif i == 2 then c.Y else c.Z
		local v = if i == 1 then dir.X elseif i == 2 then dir.Y else dir.Z
		local h = if i == 1 then half.X elseif i == 2 then half.Y else half.Z
		if math.abs(v) < 1e-6 then
			if math.abs(o) > h then
				return 0
			end
		else
			local a, b = (-h - o) / v, (h - o) / v
			if a > b then
				a, b = b, a
			end
			if a > t0 then
				t0 = a
			end
			if b < t1 then
				t1 = b
			end
			if t0 > t1 then
				return 0
			end
		end
	end
	return CAM_BETWEEN
end

local function camApply(part, want)
	camSeen[part] = true
	local cur = camSet[part]
	if want > 0.01 then
		if cur ~= want then
			part.LocalTransparencyModifier = want
			camSet[part] = want
			if not cur then
				stats.camFaded = (stats.camFaded or 0) + 1
			end
		end
	elseif cur then
		part.LocalTransparencyModifier = 0
		camSet[part] = nil
	end
end

local function camPart(part)
	if part and part.Parent then
		camApply(part, camWant(part))
	end
end

local function camHandle(h)
	if not h or h.released or not h.Part then
		return
	end
	local want = camWant(h.Part)
	camApply(h.Part, want)
	if h.Outline then
		camApply(h.Outline, want)
	end
end

local function camClear(part)
	if part and camSet[part] then
		camSet[part] = nil
		pcall(function()
			part.LocalTransparencyModifier = 0
		end)
	end
end

local function camClearHandle(h)
	if h then
		camClear(h.Part)
		camClear(h.Outline)
	end
end

-- after every live cast's pass: a part this module faded and did not test this frame is no longer drawn by it
local function camSweep()
	for part in camSet do
		if not camSeen[part] then
			camClear(part)
		end
	end
end

local function camPass(st)
	for h in st.meshes do
		if not (st.camSkip and st.camSkip[h]) then
			camHandle(h)
		end
	end
	for _, part in st.own do
		camPart(part)
	end
	for _, db in st.doubles or {} do
		for _, e in db.d.parts do
			camPart(e.part)
		end
	end
end

-- The big top's canvas is one mesh, so a box test cannot cut only the pieces beside the camera (the old wall slats'
-- nearCam rule). It fades whole when the camera comes within 22 studs of the canvas arc in plan (hidden inside 14), or
-- when the sight line from the camera to the local player crosses the arc (the camera went round beside or behind the
-- tent in a fight: crowd pass, 4 of 4 frames). From the open side at gameplay distance neither holds.
local function tentCamHide(center, back, across, R, A)
	if not camPos then
		return 0
	end
	local cv = flat(camPos - center)
	local phi = math.atan2(cv:Dot(across), cv:Dot(back))
	local pc = math.clamp(phi, -A, A)
	local dWall = (cv - (back * math.cos(pc) + across * math.sin(pc)) * R).Magnitude
	local hide = 1 - smooth((dWall - 14) / 8)
	if camFocus and hide < 1 then
		local d = flat(camFocus - center) - cv
		local a = d:Dot(d)
		if a > 1e-4 then
			local b = 2 * cv:Dot(d)
			local c = cv:Dot(cv) - R * R
			local disc = b * b - 4 * a * c
			if disc >= 0 then
				local sq = math.sqrt(disc)
				for _, u in { (-b - sq) / (2 * a), (-b + sq) / (2 * a) } do
					if u > 0 and u < 1 then
						local q = cv + d * u
						if math.abs(math.atan2(q:Dot(across), q:Dot(back))) < A + 0.1 then
							hide = 1
						end
					end
				end
			end
		end
	end
	return hide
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

-- ── Cast performance: the AtlasPetRig harbor seal ─────────────────────────────────────────────────
-- PetController poses the anchored BlockArt with BulkMoveTo at RenderPriority.Character + 1. This step runs after it
-- (Character + 2) and adds the species performance on top: every articulation group turns about its own pivot, children
-- follow, and a root motion can lift or rear the whole body. Model axes: -Z forward, +X right. Positive pitch raises the
-- front of a group (a leg swings forward); positive yaw turns it left; positive roll lifts a right wing's tip (negative
-- lifts the left's). motion.hidden = true hides the body for that frame (burned to ash, inside the Q firebird).
-- Channel map (batch rule): performances are keyed by anatomical channel; a rebuilt rig only edits this table.
local CHANNEL = table.freeze({
	spine = "Body", head = "Head", jaw = "FaceJaw", flipperL = "FinL", flipperR = "FinR", tail = "Tail",
	emitter = "Emitter", emitterL = "EmitterL", emitterR = "EmitterR",
})
L09.CHANNEL = CHANNEL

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

-- Channel-keyed pose: pose(motion, "flipperR", rot(...), w).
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

-- Flippers: the seal's fins hang back from the shoulders. raise lifts the tips (roll, + = up for both sides), swing
-- brings them forward (yaw), w = 0..1.
local function flippers(motion, raise, swing, w)
	pose(motion, "flipperR", rot(0, -swing, raise), w)
	pose(motion, "flipperL", rot(0, swing, -raise), w)
end

-- The bench (keep part) calls spread(): the seal's version is both flippers raised and swung.
local function spread(motion, yaw, raise, w)
	flippers(motion, raise, yaw, w)
end

-- Flipper tip socket (lead ruling 2 Dec 18:08): the piece of FinL/FinR farthest from its pivot at rest, cached once per
-- rig, read after the frame's pose; falls back to CastOriginL/R, then CastOrigin, when the group is missing.
local tipCache = setmetatable({}, { __mode = "k" })
local function flipperTip(st, side)
	if st.kind ~= "pet" then
		return sourcePoint(st)
	end
	local model = st.model or companionModel(st.userId)
	st.model = model
	if not model then
		return nil
	end
	local cache = tipCache[model]
	if not cache then
		cache = {}
		tipCache[model] = cache
		local rig = rigOf(model)
		for _, s in { "L", "R" } do
			local g = rig and rig.byName[CHANNEL["flipper" .. s]]
			if g and #g.pieces > 0 then
				local best, bestD = nil, -1
				for _, piece in g.pieces do
					local d = (piece.Position - g.pivot.Position).Magnitude
					if d > bestD then
						best, bestD = piece, d
					end
				end
				cache[s] = best
			end
		end
	end
	local key = if side < 0 then "L" else "R"
	local piece = cache[key]
	if piece and piece.Parent then
		return piece.Position
	end
	local socket = findAttachment(model, "CastOrigin" .. key) or findAttachment(model, "CastOrigin")
	if socket then
		return socket.WorldPosition
	end
	return model.PrimaryPart and model.PrimaryPart.Position or nil
end

-- The hold point of a prop: the avatar's hand, or the pet's right (side 1) / left (-1) flipper tip.
local function holdPoint(st, side)
	return flipperTip(st, side or 1) or sourcePoint(st)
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
		camClearHandle(h)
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
		camClear(p)
		releaseOwn(p)
	end
	table.clear(st.own)
	if st.soft then
		pcall(Soft.End, st.soft)
		st.soft = false
	end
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
-- Gags hook state at acceptance (abilityKit.hook.stage.Gags = { need, enemies = { [id] = stage } }), for the layer log.
local function gagsOf(st)
	local hook = st.kit and st.kit.hook
	local stage = type(hook) == "table" and hook.stage
	local g = type(stage) == "table" and stage.Gags
	return if type(g) == "table" then g else nil
end

-- A frame at `pos` whose +Y runs along `up` and whose -Z faces `look`.
local function alongFrame(pos, up, look)
	local y = if up.Magnitude > 1e-4 then up.Unit else UP
	local z = -look
	z = z - y * z:Dot(y)
	if z.Magnitude < 1e-3 then
		z = y:Cross(Vector3.xAxis)
		if z.Magnitude < 1e-3 then
			z = y:Cross(Vector3.zAxis)
		end
	end
	z = z.Unit
	local x = y:Cross(z)
	return CFrame.fromMatrix(pos, x, y, z)
end

-- A frame at `pos` whose +X runs along `axis` (a Cylinder's axis), +Y as close to `hint` (default up) as it can be.
local function axisFrame(pos, axis, hint)
	local x = if axis.Magnitude > 1e-4 then axis.Unit else Vector3.xAxis
	local up = hint or UP
	if math.abs(x:Dot(up.Unit)) > 0.98 then
		up = if math.abs(x.Z) < 0.9 then Vector3.zAxis else Vector3.xAxis
	end
	local y = (up - x * x:Dot(up)).Unit
	return CFrame.fromMatrix(pos, x, y, x:Cross(y))
end

local SMOOTH = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon
local GLASS = Enum.Material.Glass

-- Ball parts render as a sphere of their smallest side; a Sphere SpecialMesh makes them true ellipsoids (Studio r03:
-- the flipper, the cream, the seal's body read as small balls). Every part of the Ball pool carries one.
-- The old own part, unchanged (the seal stand-in, which waits for the L09 rig copy, and the floor scuffs and flaps).
local function plainPart(st, shape, color, material, size)
	local p = own(st, shape, color, material or SMOOTH, size or Vector3.one)
	if p and shape == "Ball" and not p:FindFirstChild("Ellipsoid") then
		local m = Instance.new("SpecialMesh")
		m.Name = "Ellipsoid"
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end
	if p then
		unstud(p)
	end
	return p
end

-- ── G02 stand-ins: a kit mesh or smoke takes an own part's place in place/park, posed from the part's old box ─────
local Standin = {}
Standin.__index = Standin

-- Box fits: (the old part's centre frame, its size) -> (the mesh's pivot frame, its size).
local FIT = {}
function FIT.ball(cf, size)
	return cf, size
end
-- a Roblox Cylinder (axis X) as a BeamCylinder (axis Y, pivot at its base); the mesh draws 1/1.33 of its box width
local BEAM_W = 1.33
function FIT.cylinder(cf, size)
	return cf * CFrame.new(-size.X * 0.5, 0, 0) * CFrame.Angles(0, 0, -math.pi / 2), Vector3.new(size.Y * BEAM_W, size.X, size.Z * BEAM_W)
end
-- a long block as a BeamCylinder along its longest axis
function FIT.line(cf, size)
	local x, y, z = size.X, size.Y, size.Z
	if x >= y and x >= z then
		return FIT.cylinder(cf, size)
	elseif z >= y then
		return cf * CFrame.new(0, 0, -z * 0.5) * CFrame.Angles(math.pi / 2, 0, 0), Vector3.new(x * BEAM_W, z, y * BEAM_W)
	end
	return cf * CFrame.new(0, -y * 0.5, 0), Vector3.new(x * BEAM_W, y, z * BEAM_W)
end
-- a flat ellipsoid (thin in Z, length Y) as a FeatherBlade rooted at its bottom, the vane's face toward -Z
function FIT.vane(cf, size)
	return cf * CFrame.new(0, -size.Y * 0.5, 0), Vector3.new(size.X, size.Y, math.max(size.Z, size.X * 0.3))
end
-- a Cylinder disc (axis X) as a RimDisc, its face along the axis
function FIT.disc(cf, size)
	return cf * CFrame.Angles(0, 0, -math.pi / 2), Vector3.new(size.Y, size.X, size.Z)
end

local function kit(st, name, color, material, fit, opts)
	opts = opts or {}
	local h = mesh(st, name, { color = color, outline = opts.outline == true, outlineColor = opts.outlineColor, transparency = 1,
		size = Vector3.one })
	if not h then
		return nil
	end
	pcall(function()
		h.Part.Material = material or SMOOTH
		h.Part.Color = color
	end)
	return setmetatable({ kind = "kit", h = h, fit = fit or FIT.ball }, Standin)
end

local function softField(st)
	if st.soft == nil then
		st.soft = false
		if Soft and Soft.Ready and Soft.Ready() then
			local ok, field = pcall(Soft.New, { castId = st.castId, quality = st.quality, speciesId = KIT_ID, floorY = st.floorY,
				warning = function(pos)
					return warningOpacity(pos)
				end, onError = noteError })
			st.soft = ok and field or false
		end
	end
	return st.soft or nil
end

local function smoke(st, color, o)
	o = o or {}
	local field = softField(st)
	if not field then
		return nil
	end
	local lobes = {}
	for i = 1, o.n or 1 do
		lobes[i] = Soft.Lobe(field, color, o.hot == true, nil, o.style, o.group)
	end
	if o.style then
		pcall(Soft.Reserve, field, color, o.style.cell or 4, o.style, o.hot == true)
	end
	return setmetatable({ kind = "smoke", lobes = lobes, o = o }, Standin)
end

function Standin:Put(cf, size, tr)
	size = size or self.size or Vector3.one
	self.size = size
	if self.kind == "smoke" then
		if not cf or tr >= 0.99 then
			return -- not placed this frame: the lobes stop emitting
		end
		local alpha = math.clamp(1 - tr, 0, 1)
		local r = math.max(0.5, (size.X + size.Y + size.Z) / 6) * (self.o.rK or 1)
		for _, tok in self.lobes do
			Soft.Place(tok, cf.Position, r, alpha)
		end
		return
	end
	if self.kind == "cyl" then
		-- r2: a short, wide cylinder (a band or ribbon) drawn as a BeamCylinder frays at its rim; it is a RimDisc
		if not self.h then
			if not cf or tr >= 0.995 then
				return
			end
			local wide = size.X < 0.6 * math.min(size.Y, size.Z)
			self.h = (kit(self.st, if wide then "RimDisc" else "BeamCylinder", self.color, self.material) or {}).h
			self.fit = if wide then FIT.disc else FIT.cylinder
			if not self.h then
				self.kind = "dead"
				return
			end
		end
	elseif self.kind == "dead" then
		return
	end
	local h = self.h
	if not cf or tr >= 0.995 then
		h:SetTransparency(1)
		h:PivotTo(PARK)
		return
	end
	local pcf, psize = self.fit(cf, size)
	h:SetSize(Vector3.new(math.max(0.05, psize.X), math.max(0.05, psize.Y), math.max(0.05, psize.Z)))
	h:PivotTo(pcf)
	h:SetTransparency(tr)
end

-- part(): balls are SphereShell, cylinders BeamCylinder; blocks stay own parts and carry the stud texture. A refused
-- mesh falls back to the old part.
local function part(st, shape, color, material, size)
	if shape == "Ball" then
		local k = kit(st, "SphereShell", color, material, FIT.ball)
		if k then
			return k
		end
	elseif shape == "Cylinder" then
		-- the mesh is chosen on the first placement, from the cylinder's proportions
		return setmetatable({ kind = "cyl", st = st, color = color, material = material }, Standin)
	end
	local p = plainPart(st, shape, color, material, size)
	if p and shape == "Block" then
		studs(p, color, material == NEON)
	end
	return p
end

local function place(p, cf, size, tr)
	if p then
		if getmetatable(p) == Standin then
			p:Put(cf, size, math.clamp(tr or 0, 0, 1))
			return
		end
		if size then
			p.Size = Vector3.new(math.max(0.05, size.X), math.max(0.05, size.Y), math.max(0.05, size.Z))
		end
		p.CFrame = cf
		p.Transparency = math.clamp(tr or 0, 0, 1)
		syncTex(p)
	end
end

local function park(p)
	if p then
		if getmetatable(p) == Standin then
			p:Put(nil, nil, 1)
			return
		end
		p.Transparency = 1
		p.CFrame = PARK
		syncTex(p)
	end
end

-- Niagara layers (species library Bigtop). Each plants facing the camera at the effect's middle.
local function bonk(st, pos, size, life, tint)
	return sburst(st, "BonkStars", { at = cameraFacing(pos), size = size, lifetime = life or 0.6, color = tint or TINT_YELLOW })
end
local function confetti(st, pos, size, life, tint)
	return sburst(st, "ConfettiBurst", { at = cameraFacing(pos), size = size, lifetime = life or 0.9, color = tint or TINT })
end
local function splat(st, pos, size, life)
	return sburst(st, "CustardSplat", { at = cameraFacing(pos), size = size, lifetime = life or 0.7, color = TINT_CREAM })
end
local function blast(st, pos, size, life)
	return sburst(st, "BombBlast", { at = cameraFacing(pos), size = size, lifetime = life or 0.9, color = TINT_YELLOW })
end

-- A point light parented to a pooled own part, destroyed with the cast.
local function castLight(st, color, range)
	local p = own(st, "Ball", color, SMOOTH, Vector3.one * 0.2)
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
		l.part.Transparency = 1
		l.light.Brightness = brightness
	end
end

-- A flat scuff ring on the floor (palette dark, alpha-blended): no bright floor disc.
local function scuff(st, center, r0, r1, t0, t1)
	local h = mesh(st, "RingTorus", { material = SMOOTH, color = SCUFF, outline = false, transparency = 0.6,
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
		local r = r0 + (r1 - r0) * easeOut(math.min(1, k * 3), 2.2)
		stamp(st, "scuff", r * (1 - k))
		h:SetSize(Vector3.new(2 * r, 0.6, 2 * r))
		h:PivotTo(CFrame.new(center + UP * 0.25))
		h:SetTransparency(0.6 + 0.4 * k ^ 1.4)
		if k >= 1 then
			free(st, h)
			return false
		end
		return true
	end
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
		for _, p in rig.parts do
			p.LocalTransparencyModifier = 1
		end
		rig.hidden = true
		hiddenModels[model] = true
	elseif rig.hidden then
		rig.hidden = false
		hiddenModels[model] = nil
		for _, p in rig.parts do
			if p.Parent then
				p.LocalTransparencyModifier = 0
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

-- ── Skinned plan rig (rebuilt L09: Bones on one MeshPart, no Articulation) ─────────────────────────
-- Same path as AbilitySpecies/L07 (S13 / L06 bone path): the motion table the performances write (keyed by CHANNEL's
-- group names) drives the rig's Bones in the model-pivot basis. A do-block keeps the module's top-level locals low.
do
local ROOT_BONES = { "Root", "Body" }
local BONE_MAP = {
	spine = { { "Body", 1 } },
	head = { { "Neck", 0.45 }, { "Head", 0.55 } },
	flipperL = { { "FrontL", 0.85 }, { "FrontFlipperL", 0.3 } },
	flipperR = { { "FrontR", 0.85 }, { "FrontFlipperR", 0.3 } },
	tail = { { "TailBase", 0.8 }, { "HindFlipperL", 0.45 }, { "HindFlipperR", 0.45 } },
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
	local species = model:GetAttribute("SpeciesId") or "L09"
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
	L09.BoneRig = rig -- Studio check: L09.BoneRig.map / .swap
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
applyPose = applyBonePose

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


-- The camera-side horizontal unit and the across unit (horizontal, square to the camera look) at a point.
local function viewAxes(at)
	local camDir = towardCamera(at)
	return camDir, Vector3.new(-camDir.Z, 0, camDir.X)
end

-- ── M1 · Slapstick: four beats, four props ──────────────────────────────────────────────────────
-- Beat 1 (WAVE F-S): a giant cartoon flipper 13 long (stands ~10 over the floor) grows from the flipper tip or the hand,
-- swings right to left across the fan with a white-hot rim on its outer edge and a red-and-white cuff; a palette-dark
-- scuff crescent runs to the fan edge by release (law 10); BonkStars at the slap.
local function slapBeat(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local radius = fp.radius or 24
	local half = rad((fp.angle or 120) / 2)
	local r0 = st.releaseAt
	local s0 = r0 - 0.1
	local sweepEnd = r0 + 0.08
	local reduced = st.quality == "Reduced"
	local paddle = kit(st, "FeatherBlade", RED, SMOOTH, FIT.vane) or part(st, "Ball", RED) -- review lessons: no pale hero; the giant flipper is circus red
	local haze = if not reduced then (kit(st, "FeatherBlade", DARK, GLASS, FIT.vane) or part(st, "Ball", DARK, GLASS)) else nil
	local rim = kit(st, "BeamCylinder", CORE, NEON, FIT.line) or part(st, "Block", CORE, NEON)
	local cuff = part(st, "Cylinder", STRIPE)
	local band = if not reduced then part(st, "Cylinder", YELLOW) else nil
	local front = mesh(st, "CrescentThin", { material = SMOOTH, color = SCUFF, outline = false, size = Vector3.one, cframe = PARK })
	local arc = {}
	for j = 1, (if reduced then 6 else 10) do
		arc[j] = plainPart(st, "Block", SCUFF)
	end
	local hit = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.25)
		pose(motion, "flipperR", rot(0, -45, 45), load)
		pose(motion, "flipperR", rot(0, 75, 25), strike)
		pose(motion, "spine", rot(0, -18, 0), load)
		pose(motion, "spine", rot(-6, 24, 0), strike)
		pose(motion, "head", rot(6, 16, 0), strike)
		pose(motion, "tail", rot(12, -16, 0), strike)
	end
	addLayer(st, function(t)
		if t < s0 then
			local g = smooth(window(t, st.windupAt, s0))
			local hp = holdPoint(st, 1)
			if hp and paddle then
				local sz = 1 + 4 * g
				place(paddle, CFrame.new(hp + UP * sz * 0.45), Vector3.new(sz * 0.42, sz, sz * 0.14), 1 - g)
			end
			stamp(st, "slapCharge", g)
			return true
		end
		local k = smooth(window(t, s0, sweepEnd))
		local fade = window(t, sweepEnd + 0.06, st.tailUntil)
		local a = half * (1 - 2 * k) -- +half (right) -> -half (left)
		local radial = (dir * math.cos(a) + right * math.sin(a)).Unit
		local motionDir = (dir * math.sin(a) - right * math.cos(a)).Unit
		local root = origin + radial * 3 + UP * 1.6
		local len = 16 * (0.55 + 0.45 * easeOut(window(t, s0, s0 + 0.06), 2)) * (1 - 0.4 * fade)
		local fdir = (radial * 0.7 + UP * 0.72).Unit
		local F = alongFrame(root + fdir * len * 0.5, fdir, motionDir)
		local tr = fade ^ 1.4
		place(paddle, F, Vector3.new(len * 0.52, len, len * 0.16), tr)
		place(haze, F * CFrame.new(0, 0, len * 0.12), Vector3.new(len * 0.57, len * 1.05, len * 0.1), 0.5 + 0.5 * fade)
		place(rim, F * CFrame.new(len * 0.2, len * 0.04, -len * 0.04), Vector3.new(0.5, len * 0.86, 0.5), math.min(1, fade * 1.6))
		place(cuff, axisFrame(root + fdir * 0.4, fdir), Vector3.new(1.3, 4.4, 4.4), tr)
		place(band, axisFrame(root + fdir * 1.2, fdir), Vector3.new(0.6, 4.8, 4.8), tr)
		stamp(st, "flipper", (1.6 + len * fdir.Y) * (1 - fade))
		local ak = window(t, r0 + 0.12, r0 + 0.4)
		for j, seg in arc do
			if t >= r0 - 0.02 and ak < 1 then
				local aj = -half + (j - 0.5) / #arc * 2 * half
				local rd = dir * math.cos(aj) + right * math.sin(aj)
				local chord = 2 * radius * math.sin(half / #arc)
				place(seg, CFrame.lookAlong(origin + rd * (radius - 0.3) + UP * 0.1, rd), Vector3.new(chord * 1.02, 0.14, 0.6), 0.1 + 0.9 * ak)
			else
				park(seg)
			end
		end
		if front and t >= r0 then
			hide(front)
		elseif front then
			local fk = window(t, s0, r0 + 0.02)
			local r = math.max(2, radius * easeOut(fk, 2))
			local chord = 2 * r * math.sin(half)
			front:SetSize(Vector3.new(1, 0.03, 0.43) * math.max(chord, r * 1.1))
			front:PivotTo(CFrame.lookAlong(origin + UP * 0.4 - dir * r * 0.35, dir))
			front:SetTransparency(0.25 + 0.75 * window(t, r0 + 0.12, r0 + 0.3))
			stamp(st, "front", r * (1 - fk))
		end
		if not hit and t >= r0 then
			hit = true
			local tip = root + fdir * len * 0.7
			cue("Slap", st, tip)
			bonk(st, tip, 12, 0.5)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(tip), size = 7, lifetime = 0.2, color = TINT_YELLOW })
		end
		return t < st.tailUntil
	end)
end

-- Beat 2 (METEOR D-S x0.85 at the target): a custard pie 10 wide (gold tin, cream top, a white-hot dollop) lobbed from
-- the left flipper or the hand lands on the target and splats: a cream crown 9 tall around a cream column, a cream ring
-- wall running out to the disc edge on the first damaging frame (upright, not a floor disc), a dark scuff, CustardSplat.
local function pieBeat(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 13.6
	local r0, at = st.releaseAt, math.max(st.contactAt, st.releaseAt + 0.04)
	local reduced = st.quality == "Reduced"
	local tin = kit(st, "RimDisc", Color3.fromRGB(204, 146, 62), SMOOTH, FIT.disc) or part(st, "Cylinder", Color3.fromRGB(204, 146, 62))
	local cream = part(st, "Ball", CUSTARD)
	local dollop = part(st, "Ball", CORE, NEON)
	local column = part(st, "Ball", CUSTARD)
	local crown = {}
	for i = 1, (if reduced then 5 else 9) do
		crown[i] = part(st, "Ball", if i % 3 == 0 then CORE else CUSTARD, if i % 3 == 0 then NEON else SMOOTH)
	end
	local ring = mesh(st, "RingWall", { material = SMOOTH, color = CUSTARD, outline = false, size = Vector3.one, cframe = PARK })
	local from = nil
	local landed = false
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.1, 0.25)
		pose(motion, "flipperL", rot(40, 0, -70), load)
		pose(motion, "flipperL", rot(-50, 20, -20), strike)
		pose(motion, "spine", rot(10, 10, 0), load)
		pose(motion, "spine", rot(-10, -8, 0), strike)
		pose(motion, "head", rot(8, -10, 0), load + strike)
	end
	local function setPie(pos, s, tr)
		place(tin, axisFrame(pos, UP), Vector3.new(1.4 * s, 10 * s, 10 * s), tr)
		place(cream, CFrame.new(pos + UP * 0.6 * s), Vector3.new(9 * s, 1.6 * s, 9 * s), tr)
		place(dollop, CFrame.new(pos + UP * 1.4 * s), Vector3.new(2.2, 1.6, 2.2) * s, tr)
	end
	addLayer(st, function(t)
		if t < r0 then
			local g = smooth(window(t, st.windupAt, r0))
			local hp = holdPoint(st, -1)
			if hp then
				from = hp
				setPie(hp + UP * 0.8, 0.25 + 0.15 * g, 1 - math.min(1, g * 3))
			end
			stamp(st, "pieHold", g)
			return true
		end
		from = from or (sourcePoint(st) or center + UP * 3)
		if t < at then
			local k = window(t, r0, at)
			local pos = from:Lerp(center + UP * 0.8, k) + UP * 5 * 4 * k * (1 - k)
			setPie(pos, 0.4 + 0.6 * k, 0)
			stamp(st, "pieFlight", 10 * (0.4 + 0.6 * k))
			return true
		end
		local k = window(t, at, at + 0.22)
		local fade = window(t, at + 0.2, st.tailUntil)
		-- the pie squashes flat and spreads; the crown and column rise and fall back
		place(tin, axisFrame(center + UP * 0.35, UP), Vector3.new(0.7, 11.5, 11.5), fade)
		place(cream, CFrame.new(center + UP * 0.6), Vector3.new(12, 0.9, 12), fade)
		park(dollop)
		local rise = math.sin(math.pi * math.min(1, window(t, at, at + 0.32)))
		place(column, CFrame.new(center + UP * (1 + 4.5 * rise)), Vector3.new(2.6, 2 + 7 * rise, 2.6), 0.05 + 0.95 * fade)
		for i, b in crown do
			local az = (i - 0.5) / #crown * 2 * math.pi
			local out = Vector3.new(math.cos(az), 0, math.sin(az))
			local h = (6 + 3 * hash(i * 3.1)) * rise
			local pos = center + out * (4 + 3.5 * easeOut(k, 2)) + UP * (1 + h)
			place(b, CFrame.new(pos), Vector3.new(1.6, 2.6, 1.6) * (1 - 0.5 * fade), 0.02 + 0.98 * fade)
		end
		stamp(st, "pieCrown", (1 + 9 * rise) * (1 - fade))
		if ring then
			local rk = easeOut(window(t, at - 0.02, at + 0.06), 2)
			local r = 5 + (radius - 5) * rk
			ring:SetSize(Vector3.new(2 * r, 2.4 * (1 - 0.6 * fade), 2 * r))
			ring:PivotTo(CFrame.new(center))
			ring:SetTransparency(0.15 + 0.85 * window(t, at + 0.12, at + 0.4))
			stamp(st, "creamRing", r * (1 - window(t, at + 0.12, at + 0.4)))
		end
		if not landed then
			landed = true
			cue("PieSplat", st, center)
			splat(st, center + UP * 3, 22, 0.7)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(center + UP * 2), size = 8, lifetime = 0.2, color = TINT_CREAM })
			bonk(st, center + UP * 6, 10, 0.45, TINT_CREAM)
		end
		return t < st.tailUntil
	end)
	addLayer(st, scuff(st, center, 4, radius * 0.9, at, at + 0.9))
end

-- Beat 3 (NOVA D-S x0.9 at the caster): a bicycle horn (yellow bulb, red tube and bell) at the hand or the flippers;
-- the bulb squeezes and the honk is an upright ring wall 8 tall of alternating red and yellow plates with white-hot lips
-- running out to the disc edge on the first damaging frame; plates in the camera's arc and near the camera are culled.
local function hornBeat(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local _, dir = frameOf(st)
	local radius = fp.radius or 14.4
	local r0, at = st.releaseAt, math.max(st.contactAt, st.releaseAt + 0.03)
	local reduced = st.quality == "Reduced"
	local bulb = part(st, "Ball", YELLOW)
	local tube = part(st, "Cylinder", RED)
	local bell = part(st, "Cylinder", RED)
	local bellIn = part(st, "Cylinder", DARK)
	local n = if reduced then 8 else 14
	local plates = {}
	for i = 1, n do
		plates[i] = { wall = part(st, "Block", if i % 2 == 0 then YELLOW else RED, NEON), lip = if not reduced then part(st, "Block", CORE, NEON) else nil }
	end
	local honked = false
	st.perform = function(t, motion)
		local load = smooth(window(t, st.windupAt, r0))
		local blow = smooth(window(t, r0 - 0.04, r0 + 0.08)) * (1 - smooth(window(t, r0 + 0.2, st.tailUntil)))
		pose(motion, "head", rot(25, 0, 0), load)
		pose(motion, "jaw", rot(-25, 0, 0), blow)
		flippers(motion, 40, 50, load * (1 - blow * 0.5))
		pose(motion, "spine", rot(12, 0, 0), blow)
		pose(motion, "tail", rot(20, 0, 0), blow)
	end
	addLayer(st, function(t)
		local hp = holdPoint(st, 1) or (center + UP * 3)
		local show = 1 - window(t, r0 + 0.25, r0 + 0.4)
		local squeeze = math.sin(math.pi * window(t, r0 - 0.06, r0 + 0.1))
		local up = (UP * 0.8 + dir * 0.6).Unit
		local s = 1.4
		place(bulb, CFrame.new(hp - up * 0.8 * s), Vector3.new(2.4, 2.4 * (1 - 0.4 * squeeze), 2.4) * s, 1 - show)
		place(tube, axisFrame(hp + up * 1.2 * s, up), Vector3.new(3 * s, 0.8 * s, 0.8 * s), 1 - show)
		place(bell, axisFrame(hp + up * 2.9 * s, up), Vector3.new(0.7 * s, 2.6 * s, 2.6 * s), 1 - show)
		place(bellIn, axisFrame(hp + up * 3.05 * s, up), Vector3.new(0.5 * s, 1.9 * s, 1.9 * s), 1 - show)
		stamp(st, "horn", show * 4)
		if t < r0 - 0.06 then
			for _, p in plates do
				park(p.wall)
				park(p.lip)
			end
			return true
		end
		local k = easeOut(window(t, r0 - 0.06, at), 1.8)
		local fade = window(t, at + 0.05, st.tailUntil)
		local r = 2 + (radius - 2) * k
		local h = 8 * (0.5 + 0.5 * k) * (1 - 0.65 * fade)
		local camDir = towardCamera(center)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		local shown = 0
		for i, p in plates do
			local az = (i - 0.5) / n * 2 * math.pi
			local radial = Vector3.new(math.cos(az), 0, math.sin(az))
			local base = center + radial * r
			local culled = radial:Dot(camDir) > math.cos(rad(55)) or (camPos ~= nil and flat(base - camPos).Magnitude < 12)
			if culled or fade >= 1 then
				park(p.wall)
				park(p.lip)
			else
				local w = 2 * math.pi * r / n * 0.82
				local up2 = (UP + radial * 0.18).Unit
				local F = alongFrame(base + up2 * h * 0.5, up2, -radial)
				place(p.wall, F, Vector3.new(w, h, 0.5), 0.1 + 0.9 * fade)
				place(p.lip, F * CFrame.new(0, h * 0.5, 0), Vector3.new(w, 0.45, 0.6), math.min(1, 0.05 + fade * 1.5))
				shown += 1
			end
		end
		stamp(st, "honkRing", if shown > 0 then h else 0)
		if not honked then
			honked = true
			cue("Honk", st, hp)
			confetti(st, hp + up * 4, 9, 0.6, TINT_YELLOW)
			burst(st, "Energy", "RingPulse", { at = cameraFacing(hp + up * 4), size = 8, lifetime = 0.35, color = TINT_YELLOW })
		end
		return t < st.tailUntil
	end)
	addLayer(st, scuff(st, center, 3, radius * 0.9, at, at + 0.7))
end

-- Beat 4 (finisher, WAVE L-S): a striped circus ball 13 across (red with a white and a yellow band) balanced on the
-- nose (pet) or over the hand (avatar) through the wind-up, bounced off at release and down the short lane: it falls
-- from its launch apex, touches down at 40% of the sweep, rises again 7.5 and lands at the lane end (top ~20 at its
-- start); a palette-dark front rides the sweep front across the lane width (law 10); BonkStars at each bounce.
local function ballBeat(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 50
	local width = fp.width or 16
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local r0 = st.releaseAt
	local reduced = st.quality == "Reduced"
	local D = 16 -- Studio full1: 13 gave the finisher 14% cover
	local ball = part(st, "Ball", RED)
	local bandA = part(st, "Cylinder", STRIPE)
	local bandB = if not reduced then part(st, "Cylinder", YELLOW) else nil
	local glint = part(st, "Ball", CORE, NEON)
	local front = mesh(st, "CrescentThick", { material = SMOOTH, color = SCUFF, outline = false, size = Vector3.one, cframe = PARK })
	local bounced, landed = false, false
	local spin = 0
	local lastT = nil
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.3)
		pose(motion, "head", rot(30, 0, 0), load)
		pose(motion, "head", rot(55, 0, 0), strike)
		pose(motion, "spine", rot(18, 0, 0), load + strike)
		lift(motion, 1.4, strike)
		flippers(motion, 30, 20, load + strike)
		pose(motion, "tail", rot(30, 0, 0), strike)
	end
	local function setBall(pos, s, tr)
		local spinCF = CFrame.fromAxisAngle(right, -spin)
		local rollFwd = spinCF:VectorToWorldSpace(dir)
		place(ball, CFrame.new(pos), Vector3.one * D * s, tr)
		place(bandA, axisFrame(pos, rollFwd), Vector3.new(2.2 * s, D * 1.02 * s, D * 1.02 * s), tr)
		place(bandB, axisFrame(pos, right), Vector3.new(1.6 * s, D * 1.02 * s, D * 1.02 * s), tr)
		place(glint, CFrame.new(pos + towardCamera(pos) * D * 0.38 * s + UP * D * 0.22 * s), Vector3.new(1.6, 1.2, 1.6) * s, math.min(1, tr * 1.5))
	end
	addLayer(st, function(t)
		local dt = if lastT then math.max(0, t - lastT) else 0
		lastT = t
		if t < r0 then
			local g = smooth(window(t, st.windupAt, r0))
			local hp = holdPoint(st, 1) or (origin + UP * 3)
			if st.kind == "pet" then
				local rt = casterRoot(st)
				hp = if rt then rt.Position + UP * 3 + dir * 2.5 else hp
			end
			spin += dt * 9 * g
			-- held small and ahead of the caster (r06: the full-size ball over the hand hid the avatar from the camera)
			setBall(hp + dir * 3 + UP * (1 + D * 0.5 * (0.25 + 0.3 * g)), 0.25 + 0.3 * g, 1 - math.min(1, g * 2.5))
			stamp(st, "ballHold", g)
			return true
		end
		local launch = (holdPoint(st, 1) or (origin + UP * 3)) + dir * 3
		local s = math.clamp((t - at) / dur, 0, 1)
		local fade = window(t, at + dur + 0.1, st.tailUntil)
		local along, extra
		if t < at then
			local k = window(t, r0, at)
			along = 3 * k
			extra = 7 * k
		elseif s < 0.4 then
			local u = s / 0.4
			along = 3 + (length - 3) * s
			extra = 7 * (1 - u * u)
		else
			local u = (s - 0.4) / 0.6
			along = 3 + (length - 3) * s
			extra = 7.5 * 4 * u * (1 - u)
		end
		if t > at + dur then
			local u = window(t, at + dur, st.tailUntil)
			along = length + 14 * u
			extra = 5 * 4 * u * (1 - u)
		end
		spin += dt * (if t >= r0 then 16 else 0)
		local pos = origin + dir * along + UP * (D * 0.5 + extra)
		if t < at then
			pos = launch:Lerp(pos, window(t, r0, at))
		end
		setBall(pos, if t < at then 0.55 + 0.45 * window(t, r0, at) else 1, fade ^ 1.3)
		stamp(st, "ball", (D + extra) * (1 - fade))
		if front then
			if t >= at and t <= at + dur + 0.1 then
				front:SetSize(Vector3.new(1, 0.04, 0.45) * width * 1.05)
				front:PivotTo(CFrame.lookAlong(origin + dir * (3 + (length - 3) * s) + UP * 0.3, dir))
				front:SetTransparency(0.15 + 0.85 * window(t, at + dur, at + dur + 0.1))
				stamp(st, "ballFront", width)
			else
				hide(front)
			end
		end
		if t >= r0 and not st.launched then
			st.launched = true
			cue("NoseBounce", st, launch)
			bonk(st, launch + UP * 2, 9, 0.4)
		end
		if s >= 0.4 and not bounced then
			bounced = true
			local p = origin + dir * (3 + (length - 3) * 0.4)
			cue("BallBounce", st, p)
			bonk(st, p + UP * 3, 16, 0.5)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(p + UP * 0.3), size = 14, lifetime = 0.6, color = TINT_FLOOR })
		end
		if s >= 1 and not landed then
			landed = true
			local p = origin + dir * length
			cue("BallLand", st, p)
			bonk(st, p + UP * 4, 20, 0.6)
			confetti(st, p + UP * 5, 18, 0.9, TINT_YELLOW)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(p + UP * 0.3), size = width * 1.6, lifetime = 0.6, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

function Moves.M1(st)
	if st.finisher or st.beat == 4 then
		ballBeat(st)
	elseif st.beat == 3 then
		hornBeat(st)
	elseif st.beat == 2 then
		pieBeat(st)
	else
		slapBeat(st)
	end
end

-- ── E · Big top mallet (STAMP D-M at the target) ───────────────────────────────────────────────────
-- A small mallet appears in the flippers (pet) or the hand (avatar) and is raised overhead; at the top of the wind-up it
-- pops in confetti and the giant mallet (barrel head 12 long x 8 across, red with yellow bands and white caps, handle 18;
-- 27 tall standing) appears head-down over the target and slams down; it stands planted on the pack (head across the
-- camera view, handle up, leaning 12 degrees to the side), hops once and settles, then pops away in confetti. Contact:
-- a white-hot squash flash and BonkStars at the head (brightest 5%), a dark crater scuff, rubble, the shock ring to the
-- D-M edge on the first damaging frame (law 10). Tier 2 second set piece: a high striker 20 tall on the far rim, whose
-- puck races up on the contact and rings the bell.
local function newMallet(st, reduced)
	-- G02: the head, bands, handle, grip and knob are one Hammer kit mesh; the Neon caps and the haze stay as stand-ins
	local hammer = kit(st, "Hammer", RED, SMOOTH, FIT.ball, { outline = true, outlineColor = DARK })
	if hammer then
		-- the yellow bands ride over the head (r1: the dark haze cylinder poked through the octagonal head; dropped)
		return {
			hammer = hammer,
			bandA = part(st, "Cylinder", YELLOW),
			bandB = part(st, "Cylinder", YELLOW),
			capA = part(st, "Cylinder", CORE, NEON),
			capB = part(st, "Cylinder", CORE, NEON),
		}
	end
	return {
		head = part(st, "Cylinder", RED),
		bandA = part(st, "Cylinder", YELLOW),
		bandB = part(st, "Cylinder", YELLOW),
		capA = part(st, "Cylinder", CORE, NEON),
		capB = part(st, "Cylinder", CORE, NEON),
		handle = part(st, "Cylinder", YELLOW),
		grip = if not reduced then part(st, "Cylinder", STRIPE) else nil,
		knob = part(st, "Ball", RED),
		haze = if not reduced then part(st, "Cylinder", DARK, GLASS) else nil,
	}
end

-- F: mallet frame (+X along the head axis, +Y up the handle, origin at the head's centre); s: scale. Returns the height
-- from the head's bottom to the knob's top.
local function poseMallet(m, F, s, tr, away)
	local L, D, H = 20 * s, 13 * s, 22 * s
	if m.hammer then
		-- Hammer: head along its Z, pivot at the head centre, handle up +Y (the head centre sits 0.15 up its height)
		place(m.hammer, F * CFrame.Angles(0, math.pi / 2, 0), Vector3.new(D, D + H + 2 * s, L * 1.08), tr)
	end
	place(m.head, F, Vector3.new(L, D, D), tr)
	local bandD = if m.hammer then D * 1.14 else D * 1.07
	place(m.bandA, F * CFrame.new(L * 0.3, 0, 0), Vector3.new(L * 0.09, bandD, bandD), tr)
	place(m.bandB, F * CFrame.new(-L * 0.3, 0, 0), Vector3.new(L * 0.09, bandD, bandD), tr)
	-- r3: the Hammer head runs to 0.54 L, so its glowing caps sit just proud of the striking faces
	local capX = if m.hammer then L * 0.55 else L * 0.5
	place(m.capA, F * CFrame.new(capX, 0, 0), Vector3.new(L * 0.04, D * 0.84, D * 0.84), tr)
	place(m.capB, F * CFrame.new(-capX, 0, 0), Vector3.new(L * 0.04, D * 0.84, D * 0.84), tr)
	local vertical = CFrame.Angles(0, 0, rad(90))
	place(m.handle, F * CFrame.new(0, D * 0.5 + H * 0.5, 0) * vertical, Vector3.new(H, 1.8 * s, 1.8 * s), tr)
	place(m.grip, F * CFrame.new(0, D * 0.5 + H * 0.84, 0) * vertical, Vector3.new(H * 0.2, 2.15 * s, 2.15 * s), tr)
	place(m.knob, F * CFrame.new(0, D * 0.5 + H + 0.7 * s, 0), Vector3.one * 2.6 * s, tr)
	if m.haze then
		-- the palette-dark shell behind the head (away from the camera): the dark value of a brick prop
		place(m.haze, F + (away or Vector3.zero) * 0.8 * s, Vector3.new(L * 1.05, D * 1.12, D * 1.12), 0.45 + 0.55 * tr)
	end
	return D + H + 2 * s
end

function Moves.E(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 22
	local r0 = st.releaseAt
	local at = math.max(st.contactAt, r0 + 0.02)
	local popAt = r0 - 0.3
	local dropAt = r0 - 0.12
	local reduced = st.quality == "Reduced"
	local mallet = newMallet(st, reduced)
	local flash = part(st, "Cylinder", CORE, NEON)
	-- the high striker (Tier 2 second set piece)
	local post = part(st, "Block", STRIPE)
	local postBand = if not reduced then part(st, "Block", RED) else nil
	local pad = part(st, "Block", DARK)
	local bellPart = part(st, "Ball", YELLOW)
	local puck = part(st, "Block", CORE, NEON)
	local light = castLight(st, YELLOW, 24)
	local camDir, across = viewAxes(center)
	local headAxis = (across * math.cos(rad(18)) + camDir * math.sin(rad(18))).Unit
	local striker = center - camDir * (radius * 0.45) + across * (radius * 0.8)
	local tint = { emissive = SCUFF, core = Color3.fromRGB(150, 110, 96), dark = DARK }
	local popped, hit, rang = false, false, false
	st.perform = function(t, motion)
		local raise = smooth(window(t, st.windupAt, popAt))
		local slam = smooth(window(t, dropAt, at))
		local rec = smooth(window(t, at + 0.15, at + 0.6))
		lift(motion, 1.2, raise * (1 - slam))
		pose(motion, "spine", rot(28, 0, 0), raise * (1 - slam))
		flippers(motion, 75, 25, raise * (1 - slam))
		pose(motion, "head", rot(15, 0, 0), raise * (1 - slam))
		pose(motion, "spine", rot(-30, 0, 0), slam * (1 - rec))
		flippers(motion, -25, 35, slam * (1 - rec))
		pose(motion, "head", rot(-20, 0, 0), slam * (1 - rec))
		pose(motion, "tail", rot(25, 0, 0), slam * (1 - rec))
	end
	addLayer(st, function(t)
		if t < popAt then
			-- the small mallet raised in the flippers / hand
			local g = smooth(window(t, st.windupAt, popAt))
			local hp = holdPoint(st, 1) or (center + UP * 3)
			local F = CFrame.fromMatrix(hp + UP * (1 + 2 * g), headAxis, UP, headAxis:Cross(UP))
			poseMallet(mallet, F * CFrame.Angles(0, 0, rad(-60 * (1 - g))), 0.14 + 0.06 * g, 1 - math.min(1, g * 3), -camDir)
			stamp(st, "malletRaise", g)
			park(flash)
		else
			if not popped then
				popped = true
				cue("MalletPop", st, center)
				confetti(st, (holdPoint(st, 1) or center) + UP * 3, 10, 0.6, TINT_YELLOW)
			end
			local grow = easeOut(window(t, popAt, popAt + 0.12), 2)
			local k = window(t, dropAt, at)
			local y
			if t < at then
				y = 4 + 24 * (1 - k * k)
			else
				y = 4 + 2.5 * math.sin(math.pi * window(t, at + 0.04, at + 0.3))
			end
			local leave = window(t, st.tailUntil - 0.35, st.tailUntil)
			local s = (0.5 + 0.5 * grow) * (1 - 0.9 * leave)
			local tr = leave ^ 2
			local lean = CFrame.fromAxisAngle(camDir, rad(-12))
			local ax, up = lean:VectorToWorldSpace(headAxis), lean:VectorToWorldSpace(UP)
			local F = CFrame.fromMatrix(center + UP * (y * s + (1 - s) * 4), ax, up, ax:Cross(up))
			local hgt = poseMallet(mallet, F, s, tr, -camDir)
			stamp(st, "mallet", (y - 4 + hgt) * (1 - leave))
			-- the contact flash: a white-hot squash disc under the head for 0.15 s
			local fk = window(t, at, at + 0.15)
			if t >= at and fk < 1 then
				place(flash, axisFrame(center + UP * 0.2, UP), Vector3.new(0.4, 13 * (1 + 0.4 * fk), 13 * (1 + 0.4 * fk)), 0.05 + 0.95 * fk)
			else
				park(flash)
			end
			if leave > 0 and not st.leftConfetti then
				st.leftConfetti = true
				confetti(st, center + UP * 10, 22, 0.8, TINT_YELLOW)
			end
		end
		if t >= at and not hit then
			hit = true
			cue("MalletBonk", st, center)
			bonk(st, center + UP * 5, 30, 0.7)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(center + UP * 4), size = 16, lifetime = 0.22, color = TINT_YELLOW })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = radius * 1.8, lifetime = 0.9, color = tint })
			burst(st, "Impact", "RubbleSpray", { at = cameraFacing(center + UP * 2), size = 18, lifetime = 0.8, color = tint })
		end
		moveLight(light, center + UP * 8, 0.6 * window(t, at - 0.02, at) * (1 - window(t, at + 0.1, at + 0.7)))
		-- the high striker: rises from the floor in the wind-up; the puck races up on the contact and rings the bell
		local rise = smooth(window(t, st.windupAt + 0.1, r0 - 0.1)) * (1 - window(t, st.tailUntil - 0.3, st.tailUntil))
		local H = 20 * rise
		local shown = if rise > 0.02 then 0 else 1
		place(pad, CFrame.new(striker + UP * 0.4), Vector3.new(4.5, 0.8, 4.5), 1 - math.min(1, rise * 2))
		place(post, CFrame.new(striker + UP * H * 0.5), Vector3.new(1.3, H, 1.3), shown)
		place(postBand, CFrame.new(striker + UP * H * 0.55), Vector3.new(1.45, H * 0.12, 1.45), shown)
		place(bellPart, CFrame.new(striker + UP * (H + 1.2)), Vector3.one * 2.8 * rise, shown)
		local pk
		if t < at then
			pk = 0
		elseif t < at + 0.3 then
			pk = easeOut(window(t, at, at + 0.3), 2.5)
		else
			pk = 1 - smooth(window(t, at + 0.35, at + 0.8))
		end
		place(puck, CFrame.new(striker + UP * (1.2 + (H - 1.5) * pk) + camDir * 0.9), Vector3.new(1.9, 1.1, 1.9), shown)
		stamp(st, "striker", H)
		if t >= at + 0.3 and not rang then
			rang = true
			cue("StrikerBell", st, striker + UP * H)
			burst(st, "Energy", "Starburst", { at = cameraFacing(striker + UP * (H + 1.2)), size = 7, lifetime = 0.3, color = TINT_YELLOW })
		end
		return t < st.tailUntil
	end)
	addLayer(st, scuff(st, center, 5, radius * 0.95, at, at + 1.0))
end

-- ── F · Cannon shot (RUSH L-L) ─────────────────────────────────────────────────────────────────────
-- Return 1 (lead, 2 Dec 22:35): the held frame is just after the shot. A red-and-yellow striped circus cannon 10 long pops
-- in beside the lane start (15 across, 20 ahead), aimed 50 degrees back across the lane and 34 up so its side reads from the follow
-- camera. The pet tucks into it (hidden from just before release until it lands). At release the muzzle blasts (BombBlast,
-- ConfettiBurst, a grey smoke ring rolling off the muzzle) and the barrel recoils; the seal (a stand-in in the seal
-- recipe's colours, a red cannonball helmet) flies a high arc (apex ~16) down the lane ahead of the caster's dash, trailing
-- two red and yellow streamers from the muzzle and a wake of confetti flakes that flutter down. The cannon stays through
-- the held frame, then fades away in confetti. The cut line: dark scuff slabs behind the sweep front, a dark crescent at
-- the front (law 10), confetti pops along the lane; BonkStars where the seal and the caster land.
-- G02: the muzzle cloud is smoke (fixed cell, short life, a little rise)
local CANNON_SMOKE = { name = "cannonSmoke", cell = 16, life = 0.7, rise = 0.12 }

-- legacy-29 p3 (11 Dec): the F cannon seal and the Q wire seal are frozen copies of the caster's own L09 companion
-- (AbilityRigDouble), so the projectile and the wire act read as this harbor seal at combat distance with its own
-- texture. `len` is the copy's nose-to-tail length in studs. nil without a companion body: the stand-in parts draw.
local function sealDouble(st, name, len)
	if not Rig then
		return nil
	end
	local model = st.model
	if not model or not model.Parent then
		model = companionModel(st.userId)
	end
	if not model then
		return nil
	end
	local ok, d = pcall(Rig.FromCompanion, model, { name = name, parent = getFolder() })
	if not ok or not d then
		return nil
	end
	-- facing: the companion's nose in its root frame (a rig not built facing -Z turns the copy sideways, G07 S41)
	local fix = CFrame.identity
	local root = model.PrimaryPart
	local head, tail
	for _, b in model:GetDescendants() do
		if b:IsA("Bone") or b:IsA("Attachment") then
			local n = string.lower(b.Name)
			if not head and n == "head" then
				head = b
			elseif not tail and string.find(n, "tail") then
				tail = b
			end
		end
	end
	if root and head and tail then
		local v = root.CFrame.Rotation:VectorToObjectSpace(head.WorldPosition - tail.WorldPosition)
		v = Vector3.new(v.X, 0, v.Z)
		if v.Magnitude > 0.05 then
			fix = CFrame.lookAlong(Vector3.zero, v.Unit):Inverse()
		end
	end
	local k = len / math.max(0.5, d.across)
	local db = { d = d, fix = fix, k = k, len = len, h = d.height * k }
	st.extra = st.extra or {}
	table.insert(st.extra, d.model)
	st.doubles = st.doubles or {}
	table.insert(st.doubles, db)
	return db
end

function Moves.F(st)
	local origin, dir, right = frameOf(st)
	local fp = st.footprint or {}
	local length = fp.length or 95
	local width = fp.width or 26
	local p1 = st.parts[1]
	local at = (type(p1) == "table" and p1.at) or st.contactAt
	local dur = math.max(0.1, sweepOf(st))
	local r0 = st.releaseAt
	local reduced = st.quality == "Reduced"
	local dashDur = 0.35 -- kit movement duration
	local FLY = 0.3 -- the seal's flight: apex about 0.09 s after the shot, mid-lane
	local start = typeof(st.origin) == "Vector3" and st.origin or origin
	local floor = Vector3.new(start.X, origin.Y, start.Z)
	-- 20 ahead of the start and 15 across: the pet follows behind and left of its owner, so at the start itself the cannon
	-- sat 12 studs from the follow camera under the HUD (rw1 r3); here it stands just right of the avatar, aimed back
	-- across the lane, so the follow camera sees its whole side (rw1 r4: aimed down the lane it read end-on)
	-- the cannon stands on the owner's side of the pet (the pet may follow on either side), so it is beside the avatar
	local _, _, ownerRoot = avatarParts(st.userId)
	local sideSign = 1
	if ownerRoot and st.kind == "pet" then
		sideSign = if (ownerRoot.Position - floor):Dot(right) < 0 then -1 else 1
	end
	local base = floor + right * (15 * sideSign) + dir * 20
	local land = origin + dir * 66 + UP * 2.6
	local CL = 10 -- barrel length
	-- aimed 50 degrees in across the lane and 34 up: the arc's first tangent, so the seal leaves along the barrel
	local AXIS = ((dir * math.cos(rad(50)) - right * (sideSign * math.sin(rad(50)))) * math.cos(rad(34)) + UP * math.sin(rad(34))).Unit
	local M0 = base + UP * 3.2 + AXIS * (CL + 0.6)
	local ctrl = M0 + AXIS * 22 -- apex ~14 (rw1 r3: an apex of 18 put the seal at the frame top)
	local cannon = {
		barrel = part(st, "Cylinder", RED),
		muzzle = part(st, "Cylinder", YELLOW),
		bandA = part(st, "Cylinder", YELLOW),
		bandB = if not reduced then part(st, "Cylinder", STRIPE) else nil,
		bandC = if not reduced then part(st, "Cylinder", YELLOW) else nil,
		breech = part(st, "Ball", RED),
		carriage = part(st, "Block", DARK),
		wheelL = kit(st, "RimDisc", YELLOW, SMOOTH, FIT.disc) or part(st, "Cylinder", YELLOW),
		wheelR = if not reduced then (kit(st, "RimDisc", YELLOW, SMOOTH, FIT.disc) or part(st, "Cylinder", YELLOW)) else nil,
		bore = part(st, "Cylinder", DARK),
	}
	local SMOKE = Color3.fromRGB(226, 220, 212)
	local puffs = {}
	for i = 1, (if reduced then 3 else 6) do
		local a = (i - 1) / (if reduced then 3 else 6) * 2 * math.pi
		puffs[i] = { p = smoke(st, SMOKE, { style = CANNON_SMOKE }) or part(st, "Ball", SMOKE), a = a, s = 0.75 + 0.5 * hash(i * 7.7) }
	end
	local smokeRing = mesh(st, "RingTorus", { material = SMOOTH, color = Color3.fromRGB(226, 220, 212), outline = false, size = Vector3.one, cframe = PARK })
	-- legacy-29 p3: the projectile is a copy of the companion (26 long, the stand-in's nose-to-tail); the stand-in
	-- parts below draw only when no companion body exists
	local dbl = sealDouble(st, "BigtopCannonSeal", 26)
	local seal = if dbl then {} else {
		body = plainPart(st, "Ball", SEAL),
		head = plainPart(st, "Ball", SEAL),
		muzzle = plainPart(st, "Ball", STRIPE),
		eye = plainPart(st, "Ball", DARK),
		eyeB = if not reduced then plainPart(st, "Ball", DARK) else nil,
		helmet = plainPart(st, "Ball", RED),
		band = if not reduced then plainPart(st, "Cylinder", YELLOW) else nil,
		finL = plainPart(st, "Ball", SEAL_DARK),
		finR = plainPart(st, "Ball", SEAL_DARK),
		tail = if not reduced then plainPart(st, "Ball", SEAL_DARK) else nil,
	}
	local ribbons = {}
	for r = 1, (if reduced then 1 else 3) do
		local segs = {}
		for j = 1, (if reduced then 5 else 8) do
			segs[j] = part(st, "Block", if r == 1 then RED elseif r == 2 then YELLOW else STRIPE)
		end
		ribbons[r] = segs
	end
	local flakes = {}
	local nFlakes = if reduced then 12 else 30
	for i = 1, nFlakes do
		local c = if i % 3 == 0 then STRIPE elseif i % 3 == 1 then RED else YELLOW
		flakes[i] = { p = part(st, "Block", c), k = 0.08 + 0.84 * (i - 1) / math.max(1, nFlakes - 1), born = nil,
			off = Vector3.new(hash(i * 2.3) - 0.5, (hash(i * 3.1) - 0.5) * 1.6, hash(i * 4.7) - 0.5) * 10 }
	end
	local slabs = {}
	for i = 1, (if reduced then 4 else 8) do
		slabs[i] = plainPart(st, "Block", SCUFF)
	end
	local front = mesh(st, "CrescentThick", { material = SMOOTH, color = SCUFF, outline = false, size = Vector3.one, cframe = PARK })
	local pops = {}
	local nPops = if reduced then 2 else 4
	for i = 1, nPops do
		pops[i] = { along = (i - 0.3) / nPops * length, done = false }
	end
	local fired, landed, sealLanded = false, false, false
	local light = castLight(st, YELLOW, 20)
	local function arc(k)
		local m = st.muzzlePos or (base + UP * 8)
		local a = 1 - k
		return m * (a * a) + ctrl * (2 * k * a) + land * (k * k)
	end
	local function arcDir(k)
		local m = st.muzzlePos or (base + UP * 8)
		local d = (ctrl - m) * (2 * (1 - k)) + (land - ctrl) * (2 * k)
		return if d.Magnitude > 1e-3 then d.Unit else dir
	end
	st.perform = function(t, motion)
		local tuck = smooth(window(t, st.windupAt, r0 - 0.05))
		local fly = smooth(window(t, r0, r0 + 0.06)) * (1 - smooth(window(t, r0 + dashDur, r0 + dashDur + 0.15)))
		local roll = window(t, r0 + dashDur, r0 + dashDur + 0.3)
		pose(motion, "spine", rot(-28, 0, 0), tuck * (1 - fly))
		pose(motion, "head", rot(-25, 0, 0), tuck * (1 - fly))
		flippers(motion, -15, -40, tuck)
		lift(motion, 1.2, tuck * (1 - fly))
		-- the stand-in seal is the projectile: the pet stays hidden from the tuck until it lands
		motion.hidden = motion.hidden or (t > r0 - 0.1 and t < r0 + dashDur + 0.02)
		pose(motion, "spine", rot(-8, 0, 0), fly)
		pose(motion, "head", rot(8, 0, 0), fly)
		pose(motion, "tail", rot(15, 0, 0), fly)
		if roll > 0 and roll < 1 then
			motion.root = (motion.root or CFrame.identity) * CFrame.Angles(0, 0, 2 * math.pi * smooth(roll))
			motion.rootPivot = Vector3.new(0, 2, 0)
		end
	end
	addLayer(st, function(t)
		-- the cannon: in during the wind-up, held through the shot, gone in confetti once the seal is well down the lane
		local appear = easeOut(window(t, st.windupAt, st.windupAt + 0.14), 2)
		local leave = window(t, r0 + 0.16, r0 + 0.42)
		if leave >= 1 and not st.cannonGone then
			st.cannonGone = true
			confetti(st, base + UP * 5, 12, 0.6, TINT_YELLOW)
		end
		local s = math.max(0.02, appear * (1 - 0.9 * leave))
		local tr = if appear < 0.02 then 1 else leave ^ 2
		local m0 = M0
		local axis = AXIS
		local recoil = math.sin(math.pi * window(t, r0, r0 + 0.25)) * 1.2
		local breechPos = base + UP * 3.2 * s - axis * recoil
		local L = CL * s
		local R = 2.1 * s
		place(cannon.barrel, axisFrame(breechPos + axis * L * 0.5, axis), Vector3.new(L, 2 * R, 2 * R), tr)
		place(cannon.muzzle, axisFrame(breechPos + axis * L * 0.96, axis), Vector3.new(0.9 * s, 2 * R + 1.2 * s, 2 * R + 1.2 * s), tr)
		place(cannon.bore, axisFrame(breechPos + axis * (L + 0.05), axis), Vector3.new(0.3 * s, 1.5 * R, 1.5 * R), tr)
		place(cannon.bandA, axisFrame(breechPos + axis * L * 0.25, axis), Vector3.new(1.1 * s, 2 * R + 0.5 * s, 2 * R + 0.5 * s), tr)
		place(cannon.bandB, axisFrame(breechPos + axis * L * 0.48, axis), Vector3.new(1.1 * s, 2 * R + 0.4 * s, 2 * R + 0.4 * s), tr)
		place(cannon.bandC, axisFrame(breechPos + axis * L * 0.7, axis), Vector3.new(1.1 * s, 2 * R + 0.5 * s, 2 * R + 0.5 * s), tr)
		place(cannon.breech, CFrame.new(breechPos), Vector3.one * 2.4 * R, tr)
		local flat = Vector3.new(axis.X, 0, axis.Z).Unit
		local side = UP:Cross(flat).Unit
		place(cannon.carriage, CFrame.lookAlong(base + flat * 1.2 * s + UP * 1.4 * s, flat), Vector3.new(3.6, 2.8, 6) * s, tr)
		place(cannon.wheelL, axisFrame(base + flat * 1.2 * s - side * 2.3 * s + UP * 2.2 * s, side), Vector3.new(0.8 * s, 4.4 * s, 4.4 * s), tr)
		place(cannon.wheelR, axisFrame(base + flat * 1.2 * s + side * 2.3 * s + UP * 2.2 * s, side), Vector3.new(0.8 * s, 4.4 * s, 4.4 * s), tr)
		stamp(st, "cannon", (3.2 + CL * axis.Y + R) * s * (1 - leave))
		local muzzlePos = breechPos + axis * (L + 0.6)
		st.muzzlePos = st.muzzlePos or m0
		if not st.popIn then
			st.popIn = true
			cue("CannonPop", st, base)
			confetti(st, base + UP * 5, 12, 0.6, TINT_YELLOW)
		end
		if t >= r0 and not fired then
			fired = true
			st.muzzlePos = muzzlePos
			cue("CannonBoom", st, muzzlePos)
			blast(st, muzzlePos + axis * 1.5, 10, 0.6)
			confetti(st, muzzlePos + axis * 5, 22, 1.0, TINT)
			if not reduced then
				confetti(st, muzzlePos + axis * 7 + UP * 2, 18, 1.0, TINT_YELLOW)
			end
		end
		moveLight(light, muzzlePos + UP * 2, 1.4 * window(t, r0 - 0.02, r0) * (1 - window(t, r0 + 0.01, r0 + 0.07)))
		-- the smoke ring rolls off the muzzle and opens
		if smokeRing then
			local sk = window(t, r0, r0 + 0.7)
			if fired and sk < 1 then
				local rr = 2.6 + 6 * easeOut(sk, 2)
				smokeRing:SetSize(Vector3.new(2 * rr, 0.8 * rr, 2 * rr))
				smokeRing:PivotTo(alongFrame(st.muzzlePos + axis * (0.8 + 4 * easeOut(sk, 2)), axis, -dir))
				smokeRing:SetTransparency(0.1 + 0.9 * sk ^ 1.5)
				stamp(st, "smokeRing", rr)
			else
				hide(smokeRing)
			end
		end
		-- a cartoon smoke cloud round the muzzle: round puffs that swell and drift up, gone by release + 0.6
		local pk = window(t, r0, r0 + 0.6)
		local side2 = axis:Cross(UP).Unit
		for _, pf in puffs do
			if fired and pk < 1 then
				local sz = (3 + 5 * easeOut(math.min(1, pk * 2.5), 2)) * pf.s
				local c = st.muzzlePos + axis * (1.5 + 2 * pk) + (side2 * math.cos(pf.a) + UP * math.sin(pf.a)) * (2 + 3 * easeOut(pk, 2)) + UP * 2 * pk
				place(pf.p, CFrame.new(c), Vector3.one * sz, 0.05 + 0.95 * pk ^ 2)
			else
				park(pf.p)
			end
		end
		return t < st.tailUntil
	end)
	-- the seal: the projectile on its arc, its streamers and its confetti wake
	addLayer(st, function(t)
		if not fired then
			for _, p in seal do
				park(p)
			end
			if dbl then
				dbl.d.model:PivotTo(PARK)
			end
			for _, segs in ribbons do
				for _, seg in segs do
					park(seg)
				end
			end
			for _, f in flakes do
				park(f.p)
			end
			return t < st.tailUntil
		end
		local u = window(t, r0, r0 + FLY)
		local k = 1 - (1 - u) ^ 1.5
		local gone = window(t, r0 + dashDur, r0 + dashDur + 0.08)
		local pos = arc(k)
		local v = arcDir(k)
		if k >= 1 then
			v = (v - UP * v.Y + dir * 0.01).Unit
		end
		local SS = if gone > 0 then 3.6 * (1 - gone) + 0.05 else 3.6
		local tr = if gone >= 1 then 1 else 0
		if gone >= 1 and not st.sealGone then
			st.sealGone = true
			confetti(st, pos + UP * 2, 18, 0.8, TINT)
		end
		local cf = CFrame.lookAlong(pos, v, UP)
		local function at_(x, y, z)
			return cf:PointToWorldSpace(Vector3.new(x, y, -z) * SS)
		end
		place(seal.body, CFrame.lookAlong(pos, v, UP), Vector3.new(2.6, 2.4, 5.4) * SS, tr)
		local headC = at_(0, 0.35, 3.0)
		place(seal.head, CFrame.lookAlong(headC, v, UP), Vector3.new(2.2, 2.1, 2.4) * SS, tr)
		place(seal.muzzle, CFrame.lookAlong(at_(0, 0.05, 4.1), v, UP), Vector3.new(1.3, 0.9, 1.0) * SS, tr)
		place(seal.eye, CFrame.new(at_(-0.6, 0.75, 3.7)), Vector3.one * 0.45 * SS, tr)
		place(seal.eyeB, CFrame.new(at_(0.6, 0.75, 3.7)), Vector3.one * 0.45 * SS, tr)
		place(seal.helmet, CFrame.lookAlong(at_(0, 1.05, 2.9), v, UP), Vector3.new(2.4, 1.4, 2.5) * SS, tr)
		place(seal.band, axisFrame(at_(0, 0.95, 2.9), cf.UpVector), Vector3.new(0.45, 2.5, 2.6) * SS, tr)
		for side, f in { [-1] = seal.finL, [1] = seal.finR } do
			local root = at_(side * 1.2, -0.2, 1.0)
			local tip = at_(side * 1.6, -0.3, -1.2)
			place(f, CFrame.lookAlong((root + tip) * 0.5, (tip - root).Unit, UP), Vector3.new(0.6, 0.35, 2.6) * SS, tr)
		end
		place(seal.tail, CFrame.lookAlong(at_(0, 0, -3.1), v, UP), Vector3.new(2.6, 0.4, 1.4) * SS, tr)
		if dbl then
			if tr >= 1 then
				dbl.d.model:PivotTo(PARK)
			else
				-- r3: grows out of the barrel over the first 40% of the arc (at full size beside the cannon it filled the
				-- follow camera, F Reduced cover 0.70), then shrinks into the landing confetti; four steps each (ScaleTo cost)
				local grow = 0.4 + 0.6 * math.floor(math.min(1, k / 0.4) * 4) / 4
				local g = math.max(0.1, 1 - math.floor(gone * 4) / 4) * grow
				Rig.Place(dbl.d, CFrame.lookAlong(pos, v, UP) * CFrame.new(0, -dbl.h * g * 0.5, 0) * dbl.fix, dbl.k * g)
				Rig.SetAlpha(dbl.d, 0)
			end
			stamp(st, "sealShot", if tr < 1 then pos.Y - origin.Y + dbl.h * 0.5 else 0)
		else
			stamp(st, "sealShot", if tr < 1 then pos.Y - origin.Y + 1.3 * SS else 0)
		end
		-- confetti puffs left hanging along the wake (Niagara: the trail's volume above the floor)
		st.wakePuffs = st.wakePuffs or {}
		for j, kk in (if reduced then { 0.45 } else { 0.25, 0.5, 0.75 }) do
			if k >= kk and not st.wakePuffs[j] then
				st.wakePuffs[j] = true
				confetti(st, arc(kk) + UP * 1.5, 22, 0.7, if j % 2 == 0 then TINT_YELLOW else TINT)
			end
		end
		if k >= 1 and not sealLanded then
			sealLanded = true
			cue("CannonLand", st, pos)
			bonk(st, pos + UP * 1.5, 12, 0.5)
		end
		-- streamers from the muzzle to the seal (overlapping segments: one connected wake)
		local tailK = k * window(t, r0 + 0.11, r0 + 0.3) -- the wake follows the seal off down the lane
		local fade = window(t, r0 + 0.2, r0 + 0.32)
		for r, segs in ribbons do
			local n = #segs
			local off = (if r == 1 then -3.2 elseif r == 2 then 3.2 else 0) -- three streamers side by side: a wide wake
			for j, seg in segs do
				local ka = tailK + (k - tailK) * (j - 1) / n
				local kb = tailK + (k - tailK) * j / n
				local a, b = arc(ka), arc(kb)
				local d = b - a
				if d.Magnitude < 0.3 or fade >= 1 then
					park(seg)
				else
					local sideV = d.Unit:Cross(UP)
					sideV = if sideV.Magnitude > 1e-3 then sideV.Unit else right
					local wig = math.sin(j * 1.9 + (t - r0) * 18 + r) * 0.6
					local mid = (a + b) * 0.5 + sideV * (off + wig) + UP * (off * 0.3)
					place(seg, CFrame.lookAlong(mid, d.Unit, sideV:Cross(d.Unit)), Vector3.new(5, 0.24, d.Magnitude * 1.15 + 0.3), 0.05 + 0.95 * fade)
				end
			end
		end
		stamp(st, "trail", if fade < 1 then (k - tailK) else 0)
		-- confetti wake: each flake leaves the arc as the seal passes and flutters down
		for i, f in flakes do
			if not f.born and k >= f.k then
				f.born = t
				f.from = arc(f.k) + f.off
			end
			if f.born then
				local age = t - f.born
				local life = window(age, 0.12, 0.28)
				if life >= 1 then
					park(f.p)
				else
					local fall = f.from - UP * (3 * age + 5 * age * age) + right * math.sin(age * 6 + i) * 0.8
					place(f.p, CFrame.new(fall) * CFrame.Angles(age * 9 + i, age * 7, age * 5 + i * 0.5), Vector3.new(4.5, 0.22, 3), life)
				end
			else
				park(f.p)
			end
		end
		return t < st.tailUntil
	end)
	addLayer(st, function(t)
		-- the cut line behind the sweep front
		local sk = window(t, at, at + dur)
		local frontAlong = length * sk
		local outK = window(t, st.tailUntil - 0.5, st.tailUntil)
		for i, slab in slabs do
			local s0 = (i - 1) / #slabs * length
			local segLen = math.clamp(frontAlong - s0, 0, length / #slabs)
			if t >= at and segLen > 0.2 then
				local mid = origin + dir * (s0 + segLen * 0.5) + right * (hash(i * 1.7) - 0.5) * 3
				place(slab, CFrame.lookAlong(mid + UP * 0.12, dir), Vector3.new(3.4 * (1 - 0.4 * outK), 0.2, segLen), 0.15 + 0.85 * outK)
			else
				park(slab)
			end
		end
		if front then
			if t >= at and t <= at + dur + 0.1 then
				front:SetSize(Vector3.new(1, 0.02, 0.45) * width * 1.02)
				front:PivotTo(CFrame.lookAlong(origin + dir * frontAlong + UP * 0.25, dir))
				front:SetTransparency(0.12 + 0.88 * window(t, at + dur, at + dur + 0.1))
				stamp(st, "rushFront", width)
			else
				hide(front)
			end
		end
		for i, p in pops do
			if not p.done and t >= at and frontAlong >= p.along + 6 then
				p.done = true
				local where = origin + dir * p.along + right * (hash(i * 5.3) - 0.5) * width * 0.5
				confetti(st, where + UP * 4, 16, 0.9, if i % 2 == 0 then TINT_YELLOW else TINT)
				bonk(st, where + UP * 3, 10, 0.4)
			end
		end
		if t >= r0 + dashDur and not landed then
			landed = true
			local rt = casterRoot(st)
			local p = (rt and rt.Position) or (origin + dir * 70)
			bonk(st, p + UP * 2, 14, 0.5)
			confetti(st, p + UP * 6, 40, 1.1, TINT)
			confetti(st, p + UP * 8 + right * 4, 32, 1.1, TINT_YELLOW)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(Vector3.new(p.X, origin.Y, p.Z) + UP * 0.3), size = 16, lifetime = 0.7, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
end

-- ── R · Jack-in-the-box (ERUPT D-S at the target) ───────────────────────────────────────────────────
-- A gift box 7 across (red, a white band, a yellow ribbon and bow) held small at the flipper or the hand is tossed
-- underhand into the pack (lands at contact). At contact the lid flies off, the four walls flop open flat to the disc
-- edge (palette dark with yellow edges: the footprint on the first damaging frame) and a red boxing glove (FistGiant,
-- knuckles up) on a yellow zigzag spring bursts up to 20 with a white-hot POW star over its knuckles; the spring
-- wobbles through the tail; the glove sinks back as the box folds away.
function Moves.R(st)
	local fp = st.footprint or {}
	local center = typeof(fp.origin) == "Vector3" and fp.origin or (st.origin or Vector3.zero)
	local radius = fp.radius or 16
	local r0 = st.releaseAt
	local at = math.max(st.contactAt, r0 + 0.04)
	local reduced = st.quality == "Reduced"
	local box = part(st, "Block", RED)
	local bandX = part(st, "Block", STRIPE)
	local ribbon = part(st, "Block", YELLOW)
	local bow = part(st, "Ball", YELLOW)
	local lid = part(st, "Block", RED)
	local flaps = {}
	for i = 1, 4 do
		flaps[i] = { flap = plainPart(st, "Block", DARK), edge = if not reduced or i % 2 == 0 then plainPart(st, "Block", YELLOW) else nil }
	end
	local coils = {}
	local helix = kit(st, "HelixCoil", YELLOW, SMOOTH, FIT.ball, { outline = true, outlineColor = DARK }) -- G02: one HelixCoil
	for i = 1, (if helix then 0 else (if reduced then 5 else 8)) do
		coils[i] = part(st, "Block", YELLOW)
	end
	local glove = mesh(st, "FistGiant", { material = SMOOTH, color = RED, outline = false, size = Vector3.one, cframe = PARK })
	local cuff = part(st, "Cylinder", STRIPE)
	local pow = mesh(st, "StarBurst", { material = NEON, color = CORE, outline = false, size = Vector3.one, cframe = PARK })
	local from = nil
	local popped = false
	local camDir, across = viewAxes(center)
	st.perform = function(t, motion)
		local load, strike = swingWeights(t, st.windupAt, r0, 0.12, 0.3)
		pose(motion, "flipperR", rot(-50, 0, 20), load)
		pose(motion, "flipperR", rot(60, 0, 40), strike)
		pose(motion, "spine", rot(-8, 0, 0), load)
		pose(motion, "spine", rot(10, 0, 0), strike)
		pose(motion, "head", rot(20, 0, 0), strike)
		local slap = math.sin(math.pi * window(t, at - 0.05, at + 0.2))
		pose(motion, "tail", rot(-30 + 60 * slap, 0, 0), math.max(strike, slap))
	end
	local function setBox(pos, s, tr, spinA)
		local F = CFrame.new(pos) * CFrame.Angles(0, spinA or 0, 0)
		local w = 7 * s
		place(box, F, Vector3.new(w, w, w), tr)
		place(bandX, F, Vector3.new(w * 1.02, w * 0.22, w * 1.02), tr)
		place(ribbon, F, Vector3.new(w * 0.18, w * 1.03, w * 1.03), tr)
		place(bow, F * CFrame.new(0, w * 0.55, 0), Vector3.new(w * 0.45, w * 0.3, w * 0.3), tr)
	end
	addLayer(st, function(t)
		if t < r0 then
			local g = smooth(window(t, st.windupAt, r0))
			local hp = holdPoint(st, 1) or (center + UP * 3)
			from = hp
			setBox(hp + UP * 1.2, 0.3, 1 - math.min(1, g * 3), 0)
			park(lid)
			stamp(st, "boxHold", g)
			return true
		end
		from = from or (sourcePoint(st) or center + UP * 3)
		if t < at then
			local k = window(t, r0, at)
			local pos = from:Lerp(center + UP * 3.5, k) + UP * 6 * 4 * k * (1 - k)
			setBox(pos, 0.3 + 0.7 * k, 0, k * 4)
			park(lid)
			for _, f in flaps do
				park(f.flap)
				park(f.edge)
			end
			stamp(st, "boxFlight", 7 * (0.3 + 0.7 * k))
			return true
		end
		local open = easeOut(window(t, at - 0.01, at + 0.05), 2)
		local fold = window(t, st.tailUntil - 0.35, st.tailUntil)
		local tr = fold ^ 1.5
		-- the box body is gone into the opened flaps: a low floor of the box remains under the spring
		setBox(center, 1, 1, 0)
		place(box, CFrame.new(center + UP * 0.4), Vector3.new(7, 0.8, 7), tr)
		local lk = window(t, at, at + 0.45)
		place(lid, CFrame.new(center + UP * (7 + 8 * easeOut(lk, 2) - 14 * lk * lk) + across * 22 * lk) * CFrame.Angles(lk * 6, 0, lk * 3), Vector3.new(7.4, 1, 7.4), if lk >= 1 then 1 else 0)
		for i, f in flaps do
			local az = (i - 1) * math.pi / 2 + math.pi / 4
			local out = Vector3.new(math.cos(az), 0, math.sin(az))
			local L = 7 + (radius - 3.5 - 7) * open
			local wide = 7 + 6 * open
			local tilt = rad(90) * (1 - open) -- 90 deg = standing wall, 0 = flat on the floor
			local hinge = center + out * 3.5
			local dirOut = (out * math.cos(tilt) + UP * math.sin(tilt)).Unit
			place(f.flap, alongFrame(hinge + dirOut * L * 0.5 + UP * 0.15, dirOut, UP), Vector3.new(wide, L, 0.4), tr)
			place(f.edge, alongFrame(hinge + dirOut * (L - 0.4) + UP * 0.3, dirOut, UP), Vector3.new(wide * 1.02, 0.8, 0.5), tr)
		end
		stamp(st, "flaps", (3.5 + (radius - 3.5) * open) * (1 - fold))
		-- the spring and the glove: overshoot then a damped wobble
		local e = window(t, at - 0.01, at + 0.1)
		local over = if e < 1 then easeOut(e, 2) * 1.08 else 1 + 0.08 * math.cos((t - at - 0.1) * 16) * math.exp(-(t - at - 0.1) * 3.5)
		local sink = smooth(fold)
		local top = 1 + 12.5 * over * (1 - sink)
		local sway = across * math.sin((t - at) * 9) * 1.2 * math.exp(-(t - at) * 2.5)
		if helix then
			local base = center + UP * 1
			local tip = center + sway + UP * top
			local axis = tip - base
			local len = axis.Magnitude
			if len > 0.1 then
				local y = axis / len
				local x = across - y * across:Dot(y)
				x = if x.Magnitude > 1e-3 then x.Unit else Vector3.xAxis
				place(helix, CFrame.fromMatrix(base, x, y, x:Cross(y)), Vector3.new(5.2, len, 5.2), tr)
			else
				park(helix)
			end
		end
		local n = #coils
		for i, c in coils do
			local y0 = 1 + (i - 1) / n * (top - 1)
			local y1 = 1 + i / n * (top - 1)
			local x0 = (if i % 2 == 0 then 1 else -1) * 2
			local p0 = center + across * x0 + sway * ((i - 1) / n) + UP * y0
			local p1 = center - across * x0 + sway * (i / n) + UP * y1
			local seg = p1 - p0
			place(c, alongFrame((p0 + p1) * 0.5, seg, camDir), Vector3.new(1.2, seg.Magnitude + 0.6, 1.2), tr)
		end
		local wrist = center + sway + UP * top
		if glove then
			glove:SetSize(Vector3.new(0.80336, 0.48547, 1) * 10)
			glove:PivotTo(CFrame.lookAlong(wrist, UP, camDir))
			glove:SetTransparency(tr)
		end
		place(cuff, axisFrame(wrist + UP * 0.2, UP), Vector3.new(1.6, 5.4, 5.4), tr)
		stamp(st, "glove", (top + 10) * (1 - sink))
		if pow then
			local pk = window(t, at, at + 0.28)
			if pk < 1 then
				local sz = 9 * (0.6 + 0.6 * easeOut(pk, 2))
				pow:SetSize(Vector3.new(1, 0.93489, 0.12488) * sz)
				pow:PivotTo(CFrame.lookAt(wrist + UP * 7.5, wrist + UP * 7.5 + camDir) * CFrame.Angles(0, 0, pk * 1.5))
				pow:SetTransparency(0.05 + 0.95 * pk ^ 1.5)
			else
				hide(pow)
			end
		end
		if not popped then
			popped = true
			cue("BoxPop", st, center)
			bonk(st, center + UP * 21, 20, 0.6)
			confetti(st, center + UP * 6, 20, 0.9, TINT_YELLOW)
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = radius * 2, lifetime = 0.6, color = TINT_FLOOR })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = radius * 1.7, lifetime = 0.8, color = TINT_FLOOR })
		end
		return t < st.tailUntil
	end)
	addLayer(st, scuff(st, center, 4, radius * 0.95, at, at + 1.0))
end

-- ── Q set piece: the house lights dim, one per client ────────────────────────────────────────────
-- b4sky (2 Dec): the grade goes through the shared SkySetPiece arbiter, which captures the base once for every
-- overlapping sky cast and restores it when the last one ends.
local SkySetPiece = optional(controllers, "SkySetPiece")
local ashSky = nil

local function acquireSky(st, center)
	if ashSky and not ashSky.done then
		if st.tailUntil > ashSky.untilAt then
			ashSky.untilAt = st.tailUntil
		end
		return ashSky
	end
	local sk = { center = center, startAt = st.windupAt + 0.2, fullAt = st.windupAt + 1.0, untilAt = st.tailUntil,
		reduced = st.quality == "Reduced" }
	local piece = SkySetPiece and SkySetPiece.Push("L09")
	sk.piece = piece
	if piece and piece:Base("Atmosphere", "Color") ~= nil then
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
	if not sk.piece then
		return
	end
	local on = smooth(window(now, sk.startAt, sk.fullAt))
	local off = smooth(window(now, sk.untilAt - 0.8, sk.untilAt))
	local camera = Workspace.CurrentCamera
	local d = if camera then (camera.CFrame.Position - sk.center).Magnitude else 0
	local near = 1 - clamp01((d - 110) / 60)
	local amount = math.min(on, 1 - off) * near
	sk.amount = amount
	-- House lights down: the world darkens a step with a warm tint so the spotlights and the striped canvas carry the
	-- frame; the Neon trim and the white-hot contacts keep their values. Never ExposureCompensation (the Director's).
	local a = sk.atmo
	sk.piece:Set({
		ColorCorrection = { Saturation = -0.08 * amount,
			Brightness = (if sk.reduced then -0.06 else -0.12) * amount,
			Contrast = 0.1 * amount, TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 226, 212), amount) },
		Atmosphere = a and {
			Color = a.Color:Lerp(Color3.fromRGB(150, 110, 100), amount * 0.6),
			Decay = a.Decay:Lerp(Color3.fromRGB(80, 40, 36), amount * 0.6),
			Haze = a.Haze + (1.6 - a.Haze) * amount * 0.6,
			Glare = a.Glare + (0 - a.Glare) * amount,
		} or nil,
	})
end

-- Q · Greatest show geometry (studs). The big top stands on the D-XL disc (radius 40) centred 45 ahead of the caster; only
-- its far half is built (an open stage toward the camera). Gate camera ~10 over the floor, 24 behind the caster, looking
-- down ~20 deg with a 70 deg field: the frame top is ~28 over the tent centre and ~38 over the far wall, so the peak
-- (55) clips while the wall, the lower roof, the wire (17) and the seal stay in frame.
local Q_WALL = 18 -- wall height (the eave)
local Q_PEAK = 55 -- the king pole's top (hero height)
local Q_ARC = 72 -- degrees each side of the far axis the canvas wraps (r01: 100 put side walls beside the camera)
local Q_SPLIT = 0.35 -- roof slats: the lit lower part to here, the shaded upper part beyond
local Q_WIRE_H = 10 -- the high wire over the floor (r02: at 17 the seal rode above the frame top)
local Q_WIRE_BACK = 8 -- the wire's distance beyond the centre (away from the camera)
local Q_WIRE_HALF = 28 -- half its span across
local ROOF_PALE = Color3.fromRGB(126, 92, 84) -- the shaded white stripe of the upper roof
local BOMB = Color3.fromRGB(58, 40, 46)
local BOWL = Color3.fromRGB(104, 22, 40)
local PIANO = Color3.fromRGB(88, 34, 30)
local SPOT = Color3.fromRGB(255, 240, 204)
-- Q · Greatest show (RAIN, MULTI: five D-XL prop waves 0.5 s apart and the D-L weight at 2.5 s, all at the target).
-- Timeline (PROGRESS Decisions): the house lights dim and the big top drops out of the sky over the field (w0+0.15 ->
-- w0+0.95, a dust skirt and confetti where it lands), spotlights switch on and swing, drum roll; the seal rides a
-- unicycle out along the high wire juggling three bombs; props rain on every wave (anvils, bowling balls, pies; the
-- piano on wave 3; a juggled bomb dropped on waves 2-4); the last thing to fall is the giant weight with the seal's face;
-- then the big top lifts away in a burst of confetti. Only the far half of the tent is built (an open stage facing the
-- camera); nothing stands between the camera and the caster. The held peak is mid-rain: tent, wire seal, falling props.
function Moves.Q(st)
	local fp = st.footprint or {}
	local partsFp = fp.parts or {}
	local firstFp = partsFp[1] or {}
	local center = typeof(firstFp.origin) == "Vector3" and firstFp.origin or (st.origin or Vector3.zero)
	local R = firstFp.radius or 40
	local reduced = st.quality == "Reduced"
	local w0 = st.windupAt
	local landAt = w0 + 1.3
	local waveAt = {}
	for k = 1, 5 do
		waveAt[k] = partAt(st, k)
	end
	local weightAt = partAt(st, 6)
	local liftAt = weightAt + 0.45
	local camDir, across = viewAxes(center)
	local back = -camDir
	local A = rad(Q_ARC)
	local P = center + UP * Q_PEAK
	acquireSky(st, center)
	local function rim(phi)
		return center + (back * math.cos(phi) + across * math.sin(phi)) * R
	end
	-- the tent's vertical offset: drops in, a small bounce on landing, lifts away after the weight
	local function tentY(t)
		if t < landAt then
			local k = window(t, w0 + 0.4, landAt)
			return 70 * (1 - k * k)
		end
		local bounce = 1.5 * math.sin(math.pi * window(t, landAt, landAt + 0.2))
		local k = window(t, liftAt, liftAt + 0.8)
		return bounce + 80 * k * k
	end

	-- Canvas, roof, pole, trim, the wire and its posts
	local nW = if reduced then 10 else 12 -- r06: 6 left a gappy tent in Reduced (cover 0.51)
	local wall, valance = {}, {}
	for i = 1, nW do
		wall[i] = part(st, "Block", if i % 2 == 0 then STRIPE else RED)
		if not reduced and i % 2 == 0 then
			valance[i / 2] = part(st, "Block", YELLOW)
		end
	end
	local nS = if reduced then 10 else 12
	local roofLo, roofHi = {}, {}
	for i = 1, nS do
		roofLo[i] = part(st, "Block", if i % 2 == 0 then STRIPE else RED)
		roofHi[i] = if not reduced then part(st, "Block", if i % 2 == 0 then ROOF_PALE else DARK) else nil
	end
	local pole = part(st, "Cylinder", YELLOW)
	local trims = if reduced then {} else { part(st, "Block", YELLOW, NEON), part(st, "Block", YELLOW, NEON) }
	-- G02: the canvas, roof, valance, pole and trim are the BigTop kit mesh with its stripe and trim inlays
	local tent = kit(st, "BigTop", RED, SMOOTH, FIT.ball, { outline = true, outlineColor = DARK })
	local tentStripe = tent and kit(st, "BigTopStripe", STRIPE, SMOOTH, FIT.ball)
	local tentTrim = tent and kit(st, "BigTopTrim", YELLOW, SMOOTH, FIT.ball)
	st.camSkip = st.camSkip or {}
	for _, k in { tent, tentStripe, tentTrim } do
		if k and k.h then
			st.camSkip[k.h] = true -- faded whole by tentCamHide in the tent layer
		end
	end
	if tent then
		for _, p in wall do
			park(p)
		end
		for _, p in valance do
			park(p)
		end
		for i = 1, nS do
			park(roofLo[i])
			park(roofHi[i])
		end
		park(pole)
		for _, p in trims do
			park(p)
		end
		wall, valance, roofLo, roofHi, trims, pole = {}, {}, {}, {}, {}, nil
		nS = 0
	end
	local wire = part(st, "Cylinder", STRIPE)
	local postA, postB = part(st, "Block", RED), part(st, "Block", RED)
	-- the seal on its unicycle (a stand-in in the seal recipe's colours) and its three bombs
	-- legacy-29 p3: the wire seal is a copy of the companion (9 long), reared nose-up on the unicycle seat
	local wdbl = sealDouble(st, "BigtopWireSeal", 9)
	local seal = {
		wheel = part(st, "Cylinder", RED),
		stem = part(st, "Block", STRIPE),
	}
	local sealStandin = if wdbl then {} else {
		body = plainPart(st, "Ball", SEAL), -- fallback: no companion body
		head = plainPart(st, "Ball", SEAL),
		muzzle = plainPart(st, "Ball", STRIPE),
		eye = plainPart(st, "Ball", DARK),
		eyeB = if not reduced then plainPart(st, "Ball", DARK) else nil,
		nose = if not reduced then plainPart(st, "Ball", DARK) else nil,
		finL = if not reduced then plainPart(st, "Ball", SEAL_DARK) else nil,
		finR = if not reduced then plainPart(st, "Ball", SEAL_DARK) else nil,
	}
	for key, p in sealStandin do
		seal[key] = p
	end
	local bombs = {}
	for j = 1, 3 do
		bombs[j] = { ball = part(st, "Ball", BOMB), spark = if not reduced then part(st, "Ball", YELLOW, NEON) else nil, landed = false,
			land = center + back * (8 - 8 * j) + across * ((j - 2) * 14), dropAt = waveAt[j + 1] - 0.45 }
	end
	-- prop slots: two sets alternate between the waves (one set in Reduced, odd waves only)
	local function newSet()
		local anvil = kit(st, "Anvil", IRON, SMOOTH, FIT.ball, { outline = true, outlineColor = DARK }) -- G02: one Anvil mesh
		return {
			{ kind = "anvil", anvil = anvil, a = if anvil then nil else part(st, "Block", IRON),
				b = if anvil or reduced then nil else part(st, "Block", IRON) },
			{ kind = "ball", a = if not reduced then part(st, "Ball", BOWL) else nil },
			{ kind = "pie", a = part(st, "Ball", CUSTARD), b = if not reduced then part(st, "Cylinder", Color3.fromRGB(204, 146, 62)) else nil },
		}
	end
	local sets = { newSet() }
	if not reduced then
		sets[2] = newSet()
	end
	local piano = { body = part(st, "Block", PIANO), keys = if not reduced then part(st, "Block", STRIPE) else nil, lid = if not reduced then part(st, "Block", DARK) else nil,
		land = center + back * 6 + across * 7, fallAt = waveAt[3] - 0.5, at = waveAt[3], done = false }
	-- the giant weight with the seal's face on its camera side
	local weight = {
		main = part(st, "Block", IRON),
		top = part(st, "Block", IRON),
		muzzle = part(st, "Ball", STRIPE),
		eyeL = part(st, "Ball", DARK),
		eyeR = part(st, "Ball", DARK),
		nose = if not reduced then part(st, "Ball", DARK) else nil,
		band = if not reduced then part(st, "Block", YELLOW) else nil,
		handle = mesh(st, "RingTorus", { material = SMOOTH, color = IRON, outline = false, size = Vector3.one, cframe = PARK }),
	}
	local spots = {}
	for j = 1, (if reduced then 2 else 3) do
		spots[j] = mesh(st, "ConeShock", { material = NEON, color = SPOT, outline = false, transparency = 0.82, size = Vector3.one, cframe = PARK })
	end
	local light = castLight(st, Color3.fromRGB(255, 200, 170), 34) -- soft: r01 washed the floor pale yellow
	local loops = {}

	st.perform = function(t, motion)
		local bow = smooth(window(t, w0, w0 + 0.35)) * (1 - smooth(window(t, w0 + 0.45, w0 + 0.6)))
		pose(motion, "spine", rot(-18, 0, 0), bow)
		pose(motion, "head", rot(-25, 0, 0), bow)
		flippers(motion, 35, 60, bow)
		motion.hidden = motion.hidden or (t > w0 + 0.6 and t < weightAt + 0.35)
		local taDa = smooth(window(t, weightAt + 0.35, weightAt + 0.6)) * (1 - smooth(window(t, st.tailUntil - 0.6, st.tailUntil)))
		pose(motion, "spine", rot(-15, 0, 0), taDa)
		pose(motion, "head", rot(-20, 0, 0), taDa)
		flippers(motion, 55, 70, taDa)
	end

	-- The big top: drops in, stands over the rain, lifts away.
	addLayer(st, function(t)
		local y = tentY(t)
		local up = UP * y
		local gone = window(t, liftAt + 0.4, liftAt + 0.8)
		local tr = gone
		-- Phase 5 fix: the whole canvas fades when the camera reaches it or looks at the player through it
		local hideWant = tentCamHide(center + up, back, across, R, A)
		st.tentHide = (st.tentHide or 0) + (hideWant - (st.tentHide or 0)) * 0.25
		local trTent = 1 - (1 - tr) * (1 - st.tentHide)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		-- never a canvas piece beside or behind the camera (the tent is seen from outside its cut)
		local function nearCam(pos)
			if not camPos then
				return false
			end
			local d = flat(pos - camPos)
			return d.Magnitude < 22 or d.Unit:Dot(-camDir) < 0.2
		end
		if tent then
			-- BigTop: 1 wide natively, 0.677 tall to the pole top; its open side (-Z) toward the camera
			local k = Q_PEAK / 0.67725
			local cf = CFrame.lookAlong(center + up, -back)
			place(tent, cf, Vector3.new(1, 0.67725, 0.53928) * k, trTent)
			place(tentStripe, cf, Vector3.new(1, 0.66221, 0.53914) * (k * 0.95736), trTent)
			place(tentTrim, cf, Vector3.new(1, 0.51457, 0.54595) * (k * 1.00515), trTent)
		end
		for i, p in wall do
			local phi = -A + (i - 0.5) / nW * 2 * A
			local e = rim(phi)
			local inward = flat(center - e).Unit
			local chord = 2 * R * math.sin(A / nW) * 1.05
			place(p, alongFrame(e + up + UP * Q_WALL * 0.5, UP, inward), Vector3.new(chord, Q_WALL, 0.6), if nearCam(e) then 1 else tr)
		end
		for j, p in valance do
			local phi = -A + (2 * j - 1) / nW * 2 * A
			local e = rim(phi)
			local inward = flat(center - e).Unit
			local chord = 2 * R * math.sin(A / nW) * 2.1
			place(p, alongFrame(e + up + inward * 0.5 + UP * (Q_WALL - 1.1), UP, inward), Vector3.new(chord, 2.2, 0.4), tr)
		end
		local chordS = 2 * R * math.sin(A / nS)
		for i = 1, nS do
			local phi = -A + (i - 0.5) / nS * 2 * A
			local e = rim(phi) + UP * Q_WALL
			local inward = flat(center - e).Unit
			local split = if roofHi[i] then Q_SPLIT else 0.92
			local m = e:Lerp(P, split)
			local off = inward * (if i % 2 == 0 then 0.18 else 0)
			local seg = m - e
			local cut = nearCam(e)
			place(roofLo[i], alongFrame((e + m) * 0.5 + up + off, seg, inward), Vector3.new(chordS * 1.02, seg.Magnitude + 0.4, 0.5), if cut then 1 else tr)
			if roofHi[i] then
				local top = e:Lerp(P, 0.95)
				local seg2 = top - m
				place(roofHi[i], alongFrame((m + top) * 0.5 + up + off, seg2, inward), Vector3.new(chordS * 0.62, seg2.Magnitude + 0.4, 0.5), if cut then 1 else tr)
			end
		end
		place(pole, axisFrame(center + up + UP * Q_PEAK * 0.5, UP), Vector3.new(Q_PEAK, 2.2, 2.2), tr)
		for k, p in trims do
			local s = if k == 1 then -1 else 1
			local e = rim(s * A) + UP * Q_WALL
			local seg = P - e
			place(p, alongFrame((e + P) * 0.5 + up, seg, camDir), Vector3.new(0.7, seg.Magnitude, 0.7), tr)
		end
		local w1 = center + back * Q_WIRE_BACK - across * Q_WIRE_HALF
		local w2 = center + back * Q_WIRE_BACK + across * Q_WIRE_HALF
		place(wire, axisFrame((w1 + w2) * 0.5 + up + UP * Q_WIRE_H, across), Vector3.new(2 * Q_WIRE_HALF, 0.4, 0.4), tr)
		place(postA, CFrame.new(w1 + up + UP * (Q_WIRE_H + 1) * 0.5), Vector3.new(1.2, Q_WIRE_H + 1, 1.2), tr)
		place(postB, CFrame.new(w2 + up + UP * (Q_WIRE_H + 1) * 0.5), Vector3.new(1.2, Q_WIRE_H + 1, 1.2), tr)
		-- early layers dim (the drop reads, but the identity frame is the rain): the tent is shown from the drop
		local shown = if y < 60 then 1 - gone else 0
		stamp(st, "bigTop", Q_PEAK * shown)
		if t >= landAt and not st.tentLanded then
			st.tentLanded = true
			cue("TentLand", st, center)
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = R * 1.2, lifetime = 0.8, color = { emissive = Color3.fromRGB(150, 118, 92), core = Color3.fromRGB(206, 184, 150), dark = Color3.fromRGB(150, 120, 96) } }) -- full1 Reduced: R * 2 in the palette dark filled the floor brown
			confetti(st, rim(-A * 0.6) + UP * 8, 26, 1.0, TINT)
			confetti(st, rim(A * 0.6) + UP * 8, 26, 1.0, TINT_YELLOW)
			cue("DrumRoll", st, center)
			local nLoops = if reduced then 1 else 3
			for j = 1, nLoops do
				local pos = center + back * 8 + across * ((j - (nLoops + 1) / 2) * 15) + UP * 20
				local h = sburst(st, "ConfettiRain", { at = function()
					return cameraFacing(pos + UP * tentY(st.t or t))
				end, size = if reduced then 76 else 58, loopFor = math.max(0.3, liftAt - t), color = if j == 2 then TINT_YELLOW else TINT })
				if h then
					table.insert(loops, h)
				end
			end
		end
		if t >= liftAt and not st.tentLifted then
			st.tentLifted = true
			cue("TentLift", st, center)
			confetti(st, center + UP * 18, 60, 1.2, TINT)
			confetti(st, center + UP * 24, 48, 1.2, TINT_YELLOW)
		end
		-- spotlights: cones from the roof that swing across the field (secondary, never the brightest)
		local lit = window(t, landAt - 0.1, landAt + 0.2) * (1 - window(t, liftAt, liftAt + 0.3))
		for j, h in spots do
			if h then
				local apex = center + up + UP * 40 + across * ((j - (#spots + 1) / 2) * 12) + back * 4
				local th = math.sin((t - w0) * 1.4 + j * 2.1) * 1.1
				local target = center + (back * math.cos(th) * 0.4 + across * math.sin(th)) * R * 0.6
				local ray = target - apex
				if lit > 0.02 then
					h:SetSize(Vector3.new(12, ray.Magnitude, 12))
					h:PivotTo(alongFrame(apex, ray, camDir))
					h:SetTransparency(1 - 0.2 * lit)
				else
					hide(h)
				end
			end
		end
		moveLight(light, center + up + UP * 24 + back * 6, 0.35 * lit)
		return t < st.tailUntil
	end)

	-- The wire seal: rides out along the wire juggling the bombs; drops one bomb on waves 2, 3 and 4.
	addLayer(st, function(t)
		local y = tentY(t)
		local w1 = center + back * Q_WIRE_BACK - across * Q_WIRE_HALF + UP * (Q_WIRE_H + y)
		local w2 = center + back * Q_WIRE_BACK + across * Q_WIRE_HALF + UP * (Q_WIRE_H + y)
		local u = smooth(window(t, landAt + 0.1, waveAt[5] + 0.3))
		local wobble = math.sin((t - w0) * 7) * 0.12
		local S = w1:Lerp(w2, 0.08 + 0.84 * u)
		local on = window(t, landAt - 0.3, landAt) * (1 - window(t, liftAt + 0.3, liftAt + 0.7))
		local tr = 1 - on
		local lean = CFrame.fromAxisAngle(back, wobble)
		local SS = 1.5 -- the wire seal reads at combat distance (r01: too small on the wire)
		local function at_(v)
			return S + lean:VectorToWorldSpace(v * SS)
		end
		local spin = (t - w0) * 6
		place(seal.wheel, axisFrame(at_(UP * 1.5), back) * CFrame.Angles(spin, 0, 0), Vector3.new(0.6, 3, 3) * SS, tr)
		place(seal.stem, CFrame.new(at_(UP * 3.6)), Vector3.new(0.35, 2.4, 0.35) * SS, tr)
		local bodyC = at_(UP * 6.6)
		place(seal.body, CFrame.lookAt(bodyC, bodyC + camDir), Vector3.new(2.8, 4.2, 2.6) * SS, tr)
		local headC = at_(UP * 9.4)
		place(seal.head, CFrame.new(headC), Vector3.one * 2.3 * SS, tr)
		place(seal.muzzle, CFrame.lookAt(headC + (camDir * 0.95 - UP * 0.3) * SS, headC + camDir * 4), Vector3.new(1.4, 0.9, 0.9) * SS, tr)
		place(seal.nose, CFrame.new(headC + (camDir * 1.35 - UP * 0.05) * SS), Vector3.new(0.5, 0.35, 0.35) * SS, tr)
		place(seal.eye, CFrame.new(headC + (camDir * 0.85 + UP * 0.4 - across * 0.45) * SS), Vector3.one * 0.42 * SS, tr)
		place(seal.eyeB, CFrame.new(headC + (camDir * 0.85 + UP * 0.4 + across * 0.45) * SS), Vector3.one * 0.42 * SS, tr)
		local juggle = math.sin((t - w0) * 12)
		for k, f in { seal.finL, seal.finR } do
			local s = if k == 1 then -1 else 1
			local raise = 0.6 + 0.25 * juggle * s
			local root = bodyC + (across * s * 1.3 + UP * 0.8) * SS
			local dirF = (across * s * 0.5 + UP * raise).Unit
			place(f, alongFrame(root + dirF * 1.1 * SS, dirF, camDir), Vector3.new(0.7, 2.4, 1.0) * SS, tr)
		end
		if wdbl then
			if tr >= 0.995 then
				wdbl.d.model:PivotTo(PARK)
			else
				-- travelling along the wire, reared 50 degrees nose-up (r2: 62 at 10 long clipped the frame top), its tail on the seat
				local orient = lean * CFrame.lookAlong(Vector3.zero, across) * CFrame.Angles(rad(50), 0, 0)
				local seat = at_(UP * 4.6)
				local pivot = seat - orient:VectorToWorldSpace(Vector3.new(0, 0.3 * wdbl.h, 0.5 * wdbl.len))
				Rig.Place(wdbl.d, CFrame.new(pivot) * orient * wdbl.fix, wdbl.k)
				Rig.SetAlpha(wdbl.d, tr)
				headC = pivot + orient:VectorToWorldSpace(Vector3.new(0, 0.5 * wdbl.h, -0.42 * wdbl.len))
			end
		end
		stamp(st, "wireSeal", if on > 0.5 then Q_WIRE_H + 10.5 * SS else 0)
		-- bombs: juggled over the head, then dropped one by one onto their wave's landing spot
		for j, b in bombs do
			local pos
			if t < b.dropAt then
				local ph = (t - w0) * 4 + j * 2.09
				pos = headC + (across * 1.8 * math.cos(ph) + UP * (1.8 + 2.6 * math.abs(math.sin(ph)))) * SS
				b.from = pos
			elseif t < b.dropAt + 0.45 then
				local k = window(t, b.dropAt, b.dropAt + 0.45)
				local from = b.from or headC
				pos = Vector3.new(from.X + (b.land.X - from.X) * k, from.Y + (b.land.Y + 0.9 - from.Y) * k * k, from.Z + (b.land.Z - from.Z) * k)
			else
				pos = nil
			end
			if pos and on > 0.02 then
				place(b.ball, CFrame.new(pos), Vector3.one * 1.9 * SS, tr)
				place(b.spark, CFrame.new(pos + UP * 1.15 * SS), Vector3.one * (0.5 + 0.2 * math.sin((t - w0) * 30 + j)) * SS, tr)
			else
				park(b.ball)
				park(b.spark)
			end
			if not b.landed and t >= b.dropAt + 0.45 then
				b.landed = true
				cue("BombBlast", st, b.land)
				blast(st, b.land + UP * 6, 30, 0.9)
				burst(st, "Impact", "ImpactFlash", { at = cameraFacing(b.land + UP * 4), size = 12, lifetime = 0.2, color = TINT_YELLOW })
				burst(st, "Impact", "ShockRingGround", { at = CFrame.new(b.land + UP * 0.3), size = 18, lifetime = 0.5, color = TINT_FLOOR })
			end
		end
		return t < st.tailUntil
	end)

	-- The prop rain: every wave drops its set (anvil, bowling ball, pie) at scattered spots across the disc; the piano on
	-- wave 3. Each falls 0.45 s from the roof, lands on its part time, settles 0.35 s and fades.
	local function propSpot(k, j)
		local th = (hash(k * 7.1 + j * 3.3) - 0.5) * 2.6
		local rr = R * (0.25 + 0.55 * hash(k * 2.3 + j * 5.9))
		return center + (back * math.cos(th) + across * math.sin(th)) * rr
	end
	local function setProp(slot, pos, tumble, tr)
		local F = CFrame.new(pos) * CFrame.Angles(tumble, tumble * 0.7, 0)
		if slot.kind == "anvil" then
			-- G02: one Anvil mesh over the old top and base blocks (6.3 tall, pivot at its floor centre)
			place(slot.anvil, F * CFrame.new(0, -2.55, 0), Vector3.new(10.5, 6.3, 4.8), tr)
			place(slot.a, F * CFrame.new(0, 1.8, 0), Vector3.new(10.5, 3.6, 4.8), tr)
			place(slot.b, F * CFrame.new(0, -1.2, 0), Vector3.new(7, 2.7, 4.5), tr)
		elseif slot.kind == "ball" then
			place(slot.a, F, Vector3.one * 7, tr)
		else
			place(slot.a, F * CFrame.new(0, 0.75, 0), Vector3.new(7.5, 2.1, 7.5), tr)
			place(slot.b, F * CFrame.Angles(0, 0, rad(90)), Vector3.new(1.8, 8.4, 8.4), tr)
		end
	end
	addLayer(st, function(t)
		local active = 0
		for k = 1, 5 do
			local set = if reduced then (if k % 2 == 1 then sets[1] else nil) else sets[(k - 1) % 2 + 1]
			if set then
				local at = waveAt[k]
				local fall0 = at - 0.45
				local endAt = at + 0.45
				local ownsSlots = t >= fall0 - 0.05 and t < endAt
				if ownsSlots then
					for j, slot in set do
						local land = propSpot(k, j)
						local pos, tr
						if t < at then
							local q = window(t, fall0, at)
							pos = land + UP * (3.5 + 40 * (1 - q * q))
							tr = 0
						else
							local q = window(t, at, at + 0.25)
							local hop = if slot.kind == "ball" then 3 * math.sin(math.pi * q) else 0
							pos = land + UP * (3.5 + hop)
							tr = window(t, at + 0.3, endAt)
						end
						setProp(slot, pos, if t < at then (t - fall0) * 6 + j else 0, tr)
						active += 1
					end
					if t >= at and not set["fired" .. k] then
						set["fired" .. k] = true
						cue("PropWave" .. k, st, center)
						for j, slot in set do
							local land = propSpot(k, j)
							if slot.kind == "pie" then
								splat(st, land + UP * 3, 18, 0.7)
							elseif not reduced or j == 1 then
								bonk(st, land + UP * 3, if slot.kind == "anvil" then 18 else 14, 0.5)
							end
						end
					end
				elseif t >= endAt and t < endAt + 0.1 then
					for _, slot in set do
						park(slot.a)
						park(slot.b)
						park(slot.anvil)
					end
				end
			end
		end
		-- the piano (wave 3): tumbles end over end, lands with a crash and stays until wave 5
		local pz = piano
		if t >= pz.fallAt and t < waveAt[5] + 0.5 then
			local pos, rotA, tr
			if t < pz.at then
				local q = window(t, pz.fallAt, pz.at)
				pos = pz.land + UP * (3.7 + 44 * (1 - q * q))
				rotA = (1 - q) * 4
				tr = 0
			else
				pos = pz.land + UP * 3.7
				rotA = 0
				tr = window(t, waveAt[5], waveAt[5] + 0.5)
			end
			local F = CFrame.lookAt(pos, pos + across) * CFrame.Angles(rotA, 0, 0)
			place(pz.body, F, Vector3.new(6.4, 7.3, 13.3), tr)
			place(pz.keys, F * CFrame.new(-3.6, 0.8, -0.1), Vector3.new(1.7, 0.7, 12), tr)
			place(pz.lid, F * CFrame.new(0.5, 3.9, 0), Vector3.new(5.6, 0.6, 12.9), tr)
			active += 1
			if t >= pz.at and not pz.done then
				pz.done = true
				cue("PianoCrash", st, pz.land)
				bonk(st, pz.land + UP * 5, 26, 0.7)
				burst(st, "Impact", "RubbleSpray", { at = cameraFacing(pz.land + UP * 2), size = 16, lifetime = 0.8, color = { emissive = SCUFF, core = STRIPE, dark = DARK } })
			end
		else
			park(pz.body)
			park(pz.keys)
			park(pz.lid)
		end
		stamp(st, "propRain", active)
		return t < st.tailUntil
	end)

	-- The weight: the last thing to fall, onto the centre (part 6, D-L), the seal's face on its camera side.
	addLayer(st, function(t)
		local fall0 = weightAt - 0.5
		if t < fall0 then
			park(weight.main)
			park(weight.top)
			park(weight.muzzle)
			park(weight.eyeL)
			park(weight.eyeR)
			park(weight.nose)
			park(weight.band)
			hide(weight.handle)
			return true
		end
		local q = window(t, fall0, weightAt)
		local squash = if t >= weightAt then 1 - 0.12 * math.sin(math.pi * window(t, weightAt, weightAt + 0.18)) else 1
		local y = 60 * (1 - q * q)
		local tr = window(t, st.tailUntil - 0.4, st.tailUntil)
		local base = center + back * 2 + UP * y
		local F = CFrame.lookAt(base, base + camDir)
		local h = 11 * squash
		place(weight.main, F * CFrame.new(0, h * 0.5, 0), Vector3.new(16, h, 10), tr)
		place(weight.top, F * CFrame.new(0, h + 1.75, 0), Vector3.new(11, 3.5, 7), tr)
		place(weight.band, F * CFrame.new(0, h * 0.18, -5.02), Vector3.new(16.1, 1.2, 0.2), tr)
		place(weight.muzzle, F * CFrame.new(0, h * 0.45, -5.1), Vector3.new(7, 3.6, 1.4), tr)
		place(weight.nose, F * CFrame.new(0, h * 0.45 + 1.4, -5.6), Vector3.new(1.8, 1.2, 1), tr)
		place(weight.eyeL, F * CFrame.new(-3.2, h * 0.75, -5.2), Vector3.one * 1.6, tr)
		place(weight.eyeR, F * CFrame.new(3.2, h * 0.75, -5.2), Vector3.one * 1.6, tr)
		if weight.handle then
			local hp = (F * CFrame.new(0, h + 3.5 + 2.6, 0)).Position
			weight.handle:SetSize(Vector3.new(6, 1.2, 6))
			weight.handle:PivotTo(CFrame.fromMatrix(hp, across, camDir, across:Cross(camDir)))
			weight.handle:SetTransparency(tr)
		end
		stamp(st, "weight", (h + 3.5 + 5.6) * (1 - tr))
		if t >= weightAt and not st.weightLanded then
			st.weightLanded = true
			cue("WeightCrash", st, base)
			bonk(st, center + UP * 6, 34, 0.7)
			burst(st, "Impact", "ImpactFlash", { at = cameraFacing(center + UP * 5), size = 20, lifetime = 0.22, color = TINT_YELLOW })
			burst(st, "Impact", "ShockRingGround", { at = CFrame.new(center + UP * 0.3), size = 60, lifetime = 0.7, color = TINT_FLOOR })
			burst(st, "Impact", "DustSkirt", { at = CFrame.new(center + UP * 0.3), size = 56, lifetime = 1.0, color = TINT_FLOOR })
			burst(st, "Impact", "RubbleSpray", { at = cameraFacing(center + UP * 2), size = 26, lifetime = 0.9, color = { emissive = SCUFF, core = STRIPE, dark = DARK } })
		end
		return t < st.tailUntil
	end)

	-- The pet's exit and return (pet casts): a confetti puff where it vanishes and where it bows again.
	if st.kind == "pet" then
		addLayer(st, function(t)
			if t >= w0 + 0.6 and not st.petPuff then
				st.petPuff = true
				local rt = casterRoot(st)
				if rt then
					confetti(st, rt.Position + UP * 2, 10, 0.7, TINT_YELLOW)
				end
			end
			if t >= weightAt + 0.35 and not st.petBack then
				st.petBack = true
				local rt = casterRoot(st)
				if rt then
					confetti(st, rt.Position + UP * 2, 10, 0.7, TINT)
				end
			end
			return t < weightAt + 0.4
		end)
	end
	addLayer(st, scuff(st, center, 6, 28, weightAt, weightAt + 1.2))
end

-- ── Gags hook: a star pip per gag over the enemy, circling stars at the daze ──────────────────────────────
-- Driven by the server's `stage` Mark targets (enemy-less, phase = "stage", key = "Gags", stageOf = enemy id, stage,
-- statue = dazed) of this client's L09 casts. Drawn outside any one cast (a pseudo state on the server clock), so a daze
-- landed by a short M1 beat keeps its stars for the full Stun.
local recent = {} -- castId -> finished cast state (8 s), for late events
local GAG_LIFE = 6 -- kit: a gag clears 6 s after the last hit that added it
local GAG_DAZE = 1.5 -- kit: Stun duration
local GAG_CAP = { Full = 10, Reduced = 4 } -- enemies with drawn stars at once (the Stun itself is never capped)
local gagSt = { castId = "L09Gags", kind = "gags", quality = "Full", meshes = {}, own = {}, ownCount = 0, flips = {}, layers = {}, floorY = 0 }
local gagEnemies = {} -- enemy id -> { model, stage, dazed, at, untilAt, stars = { handles } }
L09.Gags = gagEnemies

local function enemyModel(id)
	for _, m in CollectionService:GetTagged("BatEnemy") do
		if m:GetAttribute("EnemyId") == id then
			return m
		end
	end
	return nil
end

local function gagStage(st, id, stage, dazed)
	local now = serverNow()
	local g = gagEnemies[id]
	if not g then
		local count = 0
		for _ in gagEnemies do
			count += 1
		end
		if count >= (GAG_CAP[st.quality] or GAG_CAP.Full) then
			return
		end
		local model = enemyModel(id)
		if not model then
			return
		end
		gagSt.quality = st.quality
		g = { model = model, stage = 0, stars = {}, at = now, untilAt = now + GAG_LIFE }
		for i = 1, 3 do
			g.stars[i] = mesh(gagSt, "StarBurst", { material = NEON, color = if i == 1 then CORE else YELLOW, outline = false, size = Vector3.one, cframe = PARK })
		end
		gagEnemies[id] = g
	end
	g.stage = math.max(g.stage, math.clamp(stage, 0, 3))
	if stage <= 0 then
		g.untilAt = now
		return
	end
	if dazed and not g.dazed then
		g.dazed = true
		g.at = now
		g.untilAt = now + GAG_DAZE
		stats.dazes = (stats.dazes or 0) + 1
		cue("Daze", st, nil)
		local model = g.model
		gagSt.quality = st.quality
		sburst(gagSt, "DizzyStars", { at = function()
			local cf, size = model:GetBoundingBox()
			return cameraFacing(cf.Position + UP * (size.Y * 0.5 + 1.5))
		end, size = 9, loopFor = GAG_DAZE, color = TINT_YELLOW })
	elseif not g.dazed then
		g.untilAt = now + GAG_LIFE
	end
	stats.gags = (stats.gags or 0) + 1
end

local function onGag(payload)
	if type(payload) ~= "table" or payload.verb ~= "Mark" then
		return
	end
	local st = casts[payload.castId] or recent[payload.castId]
	if not st then
		return
	end
	for _, target in payload.targets or {} do
		if type(target) == "table" and target.enemyId == nil and target.phase == "stage" and target.key == "Gags" and target.stageOf ~= nil then
			gagStage(st, target.stageOf, tonumber(target.stage) or 0, target.statue == true)
		end
	end
end

local function stepGags(now)
	if not next(gagEnemies) then
		return
	end
	local camera = Workspace.CurrentCamera
	local camPos = camera and camera.CFrame.Position or Vector3.zero
	local camRight = camera and unitFlat(camera.CFrame.RightVector, Vector3.xAxis) or Vector3.xAxis
	for id, g in gagEnemies do
		local model = g.model
		if now >= g.untilAt or not model or not model.Parent then
			for _, h in g.stars do
				free(gagSt, h)
			end
			gagEnemies[id] = nil
			continue
		end
		local cf, size = model:GetBoundingBox()
		local top = cf.Position + UP * (size.Y * 0.5 + 1.4)
		for i, h in g.stars do
			if h then
				if g.dazed or i <= g.stage then
					local pos
					if g.dazed then
						local a = (now - g.at) * 7 + i * 2 * math.pi / 3
						pos = top + Vector3.new(math.cos(a) * 2.3, 0.35 * math.sin(a * 2), math.sin(a) * 2.3)
					else
						pos = top + camRight * ((i - (g.stage + 1) / 2) * 1.7) + UP * 0.25 * math.sin((now - g.at) * 6 + i)
					end
					local sz = if g.dazed then 2.1 else 1.6
					h:SetSize(Vector3.new(1, 0.93489, 0.12488) * sz)
					h:PivotTo(CFrame.lookAt(pos, camPos) * CFrame.Angles(0, 0, (now - g.at) * 3 + i))
					h:SetTransparency(0)
				else
					h:SetTransparency(1)
				end
			end
		end
	end
end

L09.Recent = recent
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
	st.gagsAtAccept = gagsOf(st)
	local move = Moves[st.slot]
	if move then
		local ok, err = pcall(move, st)
		if not ok then
			noteError(err)
			warn("[L09] " .. tostring(err))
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
		return
	end
	stats.frames += 1
	refreshWarnings()
	camRefresh()
	local now = serverNow()
	-- Performances first, so the sockets the layers read (the flipper tips) are this frame's pose.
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
		L09.Stats.poseMicros += us
		L09.Stats.poseFrames += 1
		L09.Stats.poseMaxMicros = math.max(L09.Stats.poseMaxMicros, us)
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
		if ok then
			ok, err = pcall(camPass, st)
		end
		if st.soft then
			pcall(Soft.Flush, st.soft, st.t)
		end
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
	camSweep()
	local okGags, errGags = pcall(stepGags, now)
	if not okGags then
		noteError(errGags)
	end
	if not L09.frozen then
		local ok, err = pcall(stepSky, now)
		if not ok then
			noteError(err)
		end
	end
end

-- ── Start ────────────────────────────────────────────────────────────────────────────────────────
function L09.Start()
	if started then
		return
	end
	started = true
	L09.connections = {}
	RunService:BindToRenderStep("L09SpeciesLayers", Enum.RenderPriority.Character.Value + 2, function()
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
		if not remote or L09.stopped then
			return
		end
		L09.connections[#L09.connections + 1] = remote.OnClientEvent:Connect(function(kind, payload)
			-- the Gags hook: the server's stage Mark targets for this client's L09 casts
			if kind == "CastVerb" then
				local okGag, errGag = pcall(onGag, payload)
				if not okGag then
					stats.errors += 1
					stats.lastError = tostring(errGag)
				end
			end
			local ok, err = pcall(onEvent, kind, payload)
			if not ok then
				stats.errors += 1
				stats.lastError = tostring(err)
			end
		end)
	end)
	-- Warm the sheets this kit plays (sheets requested while the switch is off are warmed when it turns on, v236).
	if Flip and Flip.Preload then
		local list = { { "Energy", "RingPulse" }, { "Energy", "Starburst" }, { "Energy", "BeamStrip" },
			{ "Impact", "ImpactFlash" }, { "Impact", "SpeedCone" }, { "Impact", "ShockRingGround" }, { "Impact", "DustSkirt" },
			{ "Impact", "RubbleSpray" } }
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
function L09.Debug()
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
	return { stats = stats, pose = L09.Stats, live = live, sky = ashSky ~= nil,
		species = Species ~= nil, speciesEffects = Species and (function()
			local out = {}
			for k in Species do
				table.insert(out, k)
			end
			return out
		end)() or nil }
end

-- Studio capture helper: wait for the next L09 cast of `slot` (optionally `kind` "avatar"/"pet"), then freeze the
-- Cast Director clock (which also holds these layers) at st[field] + offset. Returns the cast's clocks.
function L09.WaitFreeze(slot, field, offset, kind, timeout)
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
		L09.frozen = true
	end
	return { castId = st.castId, slot = st.slot, beat = st.beat, kind = st.kind, windupAt = st.windupAt, releaseAt = st.releaseAt,
		contactAt = st.contactAt, tailUntil = st.tailUntil, frozenAt = clockOf(st.castId), quality = st.quality }
end

function L09.FreezeAt(castId, field, offset)
	local st = casts[castId]
	if not IS_STUDIO or not st then
		return { error = "no cast" }
	end
	if Director and Director.Thaw then
		Director.Thaw()
	end
	L09.frozen = false
	local target = (st[field or "releaseAt"] or st.releaseAt) + (offset or 0)
	local deadline = os.clock() + 10
	while clockOf(castId) < target and os.clock() < deadline do
		task.wait()
	end
	if Director and Director.Freeze then
		Director.Freeze()
		L09.frozen = true
	end
	return { castId = castId, frozenAt = clockOf(castId) - st.windupAt }
end

function L09.Thaw()
	L09.frozen = false
	if Director and Director.Thaw then
		return Director.Thaw()
	end
	return false
end

-- Studio hot reload: stop this copy (bindings, listeners, live casts, the ash sky, hidden bodies) and require a fresh clone.
function L09.Stop()
	L09.stopped = true
	RunService:UnbindFromRenderStep("L09SpeciesLayers")
	for _, c in L09.connections or {} do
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

function L09.Reload(moduleInstance)
	if not IS_STUDIO or typeof(moduleInstance) ~= "Instance" then
		return false
	end
	L09.Stop()
	local fresh = require(moduleInstance)
	local bridge = player:FindFirstChild("L09StudioBridge")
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

function L09.LayerLog(castId)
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
function L09.Probe(effect, at, size)
	if not IS_STUDIO or not Flip then
		return nil
	end
	local ok, h = pcall(Flip.Burst, LIB, effect or "FireBurst", { at = CFrame.new(at or Vector3.new(10, 10, 340)), size = size or 40, castId = "l18probe",
		quality = "Full", speciesId = KIT_ID, color = TINT, loopFor = 3 })
	return { ok = ok, handle = ok and h ~= nil, err = (not ok) and tostring(h) or nil, budget = Flip.Budget and Flip.Budget("l18probe") }
end

-- Studio bench: re-pose cost of n L09 atlas bodies with a full cast pose (the re-pose is per L09 body only).
function L09.Bench(n, frames)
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

L09.Moves = Moves

-- Command-bar code runs in another VM; Studio verification reaches this module through a BindableFunction.
if IS_STUDIO and player then
	task.defer(function()
		if player:FindFirstChild("L09StudioBridge") then
			return
		end
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "L09StudioBridge"
		bridge.OnInvoke = function(command, ...)
			local fn = L09[command]
			if type(fn) ~= "function" then
				return { error = "unknown command " .. tostring(command) }
			end
			return fn(...)
		end
		bridge.Parent = player
	end)
end

L09.Start()

return L09
