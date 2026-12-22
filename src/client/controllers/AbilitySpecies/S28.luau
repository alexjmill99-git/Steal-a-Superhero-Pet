--!nonstrict
-- S28 Inkwake species hero layers (pet ability overhaul, Phase 4 batch 6). Loaded by CastDirector's species loader.
-- Template seam: batch 5's skinned gazelle template (skinned body-plan rig, channel -> bone map, J3 Reduced fix, K3 law 11 fix,
-- SkySetPiece). Decisions: D:\Roblox\SuperheroPetsbility\S28\PROGRESS.md ("Decisions").
--
-- Self-starting: listens to EchowingNet.CastFX itself and acts only while ReplicatedStorage.AbilityOverhaul is true
-- and only for casts whose abilityKit.kitId == "S28". The Cast Director draws the shared spectacle stack; this module
-- draws Inkwake's living ink: glossy ink-black studded tentacles with bioluminescent cyan sucker rings whipping out of
-- splats (M1), the 26-tall brine curtain pouring from nothing and sweeping the lane (E), the shadow stain that crosses
-- the floor and erupts as a crown of eight arms (F), the ink braid that winds up as every pool drains home (R), and the
-- Q: a flat glossy black sea under a darkened sky, cyan rings pulsing outward, eight 50-tall tentacles rising round the
-- rim and slamming one after another, then a wine-plum eye opening in the ink as the sea drains into it.
-- Every hero has a white-hot or cyan lit edge, the ink body and a violet-ink (palette dark) haze or outline.
--
-- The pet performs every move itself (re-posed at RenderPriority Character+2 after PetController and BodyPlanPose,
-- through the channel map; never hidden). Avatar casts never pose the avatar: the jets and tentacles start at the hand.
--
-- Hook "Ink pools" (server op `ink`): pools arrive as ground Mark CastVerbs (phase "apply", echo = pool id, radius,
-- duration) and are drawn here as glossy black pools with a cyan rim for their lifetime; a "strike" (ink = id) whips a
-- tentacle out of that pool; a "detonate" (drain) slides the pool toward the caster and removes it.
-- abilityKit.hook.ink = { pools, footprints, drain, reach } lists the pools a cast strikes from or drains.
--
-- Every element runs on CastDirector.Clock(castId) and the server's part times; casts end on the cast clock (G19).
-- Pool geometry is acquired under the castId and quality, so the Director's End frees it. Every species part fades
-- through GroundReaction's warning factor (law 11, K3 fix). The Q's sky goes through the shared SkySetPiece arbiter.
--
-- Niagara: shared /Game/AbilityLib Energy and Impact effects plus six species systems from
-- /Game/AbilityLib/Species/S28 (NS_InkSplat, NS_InkCurtain, NS_InkBurst, NS_InkSwirl, NS_AbyssSea, NS_EyeDrain),
-- registered by the generated Vfx/S28InkwakeNiagara module as library "Inkwake" once baked.


local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

local controllers = script.Parent.Parent
local CastDirector = require(controllers:WaitForChild("CastDirector"))
local Pool = require(controllers:WaitForChild("VfxMeshPool"))
local Flip = require(controllers:WaitForChild("AbilityFlipbookPlayer"))
local Ground = require(controllers:WaitForChild("GroundReaction"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Library = require(Shared:WaitForChild("Vfx"):WaitForChild("AbilityLibrary"))
local MeshKit = require(Shared:WaitForChild("Vfx"):WaitForChild("MeshKit"))
local BodyPlanPose = require(Shared:WaitForChild("Pets"):WaitForChild("BodyPlanPose"))
local SkySetPiece = require(controllers:WaitForChild("SkySetPiece"))

-- The generated species library (absent until the first bake is uploaded; every species burst is pcall-guarded and
-- the shared layers carry the move meanwhile).
do
	local vfx = Shared:FindFirstChild("Vfx")
	local generated = vfx and vfx:FindFirstChild("S28InkwakeNiagara")
	if generated then
		-- The generated module only returns its entries; register them as AbilityLibrary.Inkwake (S05 pattern).
		-- Studio phase 2 Dec, gate run 1: without this every species burst fell back to the shared stand-ins.
		local ok, entries = pcall(require, generated)
		if ok and type(entries) == "table" and next(entries) ~= nil then
			Library.Inkwake = Library.Inkwake or entries
		end
	end
end

local PetController
do
	local module = controllers:FindFirstChild("PetController")
	if module then
		local ok, result = pcall(require, module)
		if ok then
			PetController = result
		end
	end
end

local KIT_ID = "S28"
-- Species art palette (Decisions): glossy ink black bodies (never the palette dark: that is the violet-ink haze and
-- outline), bioluminescent cyan Neon for sucker rings, rims and glints, a white-hot cyan core, a deep sea cyan, and
-- the wine-plum eye (Tier 3 third hue). Template role names kept for the keep parts: `lime` = lit edge, `grey`.
local ART = {
	core = Color3.fromRGB(214, 255, 250),
	saturated = Color3.fromRGB(30, 235, 225),
	deep = Color3.fromRGB(0, 126, 134),
	dark = Color3.fromRGB(40, 28, 64),
	complement = Color3.fromRGB(118, 26, 78),
	lime = Color3.fromRGB(120, 255, 240),
	grey = Color3.fromRGB(58, 52, 78),
	cloud = Color3.fromRGB(30, 26, 44),
	black = Color3.fromRGB(14, 13, 22),
	gold = Color3.fromRGB(230, 70, 150),
	ink = Color3.fromRGB(16, 15, 26),
	sheen = Color3.fromRGB(54, 44, 86),
	plum = Color3.fromRGB(118, 26, 78),
	plumHot = Color3.fromRGB(236, 86, 160),
}
local SPECIES_LIB = "Inkwake"
local UP = Vector3.yAxis
local rad = math.rad
local clamp = math.clamp
local localPlayer = Players.LocalPlayer
local IS_STUDIO = RunService:IsStudio()
local ENEMY_TAG = "BatEnemy"

-- ── Species data (batch 6 template: the channel -> bone map and the fallback groups are in the head part) ──
-- Cast performance (InkwakeRig, cephalopod; skinned body-plan seam from S13 via the batch 5 template)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Channels (model space, the pet faces -Z): Body (crown, head and mantle; +X pitch lifts the front), Siphon, and one
-- channel per arm half: Arm<n><S> (inner half) and Tip<n><S> (outer half). Pair 1 is the front pair. Arm deltas are
-- built by armPose() about each arm's own rest azimuth (ARM_AZ, from BodyPlanProfiles/S28 arms[n].azimuth_deg).
-- Retarget is a map edit (B6, H3): channel -> { { bone, weight } }.
local BONE_MAP = {
	Body = { { "Body", 1 } },
	Siphon = { { "Siphon", 1 } },
}
for n = 1, 4 do
	for _, s in { "L", "R" } do
		BONE_MAP["Arm" .. n .. s] = { { "Arm" .. n .. s, 1 } }
		BONE_MAP["Tip" .. n .. s] = { { "ArmTip" .. n .. s, 1 } }
	end
end
local ARM_AZ = { 39.8, 63.5, 131.7, 160.2 }
-- Atlas / native fallback (rigs land mid-batch): channel -> group name.
local GROUP_MAP = { Body = "Body", Siphon = "Siphon" }
local GROUP_ORDER = { "Body", "Siphon" }
for n = 1, 4 do
	for _, s in { "L", "R" } do
		GROUP_MAP["Arm" .. n .. s] = "Arm" .. n .. s
		GROUP_MAP["Tip" .. n .. s] = "ArmTip" .. n .. s
		table.insert(GROUP_ORDER, "Arm" .. n .. s)
		table.insert(GROUP_ORDER, "ArmTip" .. n .. s)
	end
end
-- ownPart's default colour when a call passes none (batch 6: the kit's saturated role, never pure white).
local OWN_DEFAULT_COLOR = ART.ink

local Species = {}

-- ── State ────────────────────────────────────────────────────────────────────────────────────────
local casts = {} -- castId -> cast
local cues = {} -- unused by S28 (kept for the Debug keep part)
local pools = {} -- pool id -> { pos, radius, untilAt, parts, born, drain }
local folder
local partFree = {}
local stats = {
	casts = 0, active = 0, peakOwnParts = 0, ownParts = 0, poseMicros = 0, poseFrames = 0, poseMaxMicros = 0,
	law11Faded = 0, forms = 0, strikes = 0, hiddenFrames = 0, pools = 0, poolStrikes = 0, drains = 0, tentacles = 0,
}
Species.Stats = stats

-- ── Helpers ──────────────────────────────────────────────────────────────────────────────────────
local function serverNow()
	return Workspace:GetServerTimeNow()
end

local function clockOf(cast)
	local ok, t = pcall(CastDirector.Clock, cast.id)
	return if ok and type(t) == "number" then t else serverNow()
end

local function qualityOf(cast)
	-- Batch 4 template defect (L08, 2 Dec): the Director answered "Full" at acceptance for a Reduced Effects player,
	-- so the local player's ReducedEffects attribute wins; the Director's answer is used otherwise.
	if localPlayer and localPlayer:GetAttribute("ReducedEffects") == true then
		cast.q = "Reduced"
		return "Reduced"
	end
	local ok, q = pcall(CastDirector.Quality, cast.id)
	if ok and (q == "Full" or q == "Reduced") then
		cast.q = q
	end
	return cast.q or "Full"
end

local function reduceFlashes()
	local ok, r = pcall(CastDirector.ReduceFlashes)
	return ok and r == true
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

-- 0 -> 1 -> 0 spike at `at`: rises over `up`, falls over `down`.
local function spike(t, at, up, down)
	if t < at - up or t > at + down then
		return 0
	end
	if t <= at then
		return smooth(1 - (at - t) / up)
	end
	return 1 - smooth((t - at) / down)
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

local function floorAt(cast, p)
	local ok, sample = pcall(Ground.Sample, p + UP * 3)
	if ok and type(sample) == "table" and type(sample.y) == "number" and math.abs(sample.y - p.Y) < 12 then
		return Vector3.new(p.X, sample.y, p.Z), sample.color
	end
	return Vector3.new(p.X, cast.floorY or p.Y, p.Z), nil
end

local function cameraPos()
	local cam = Workspace.CurrentCamera
	return cam and cam.CFrame.Position or Vector3.zero
end

-- A frame at `p` whose -Z faces the camera in plan, turned `turn` degrees off it (no flat camera cards: the
-- comic stars are crossed in pairs and turned off the view axis).
local function facingCamera(p, turn)
	local toCam = unitFlat(cameraPos() - p)
	local cf = CFrame.lookAt(p, p + toCam)
	return if turn then cf * CFrame.Angles(0, rad(turn), 0) else cf
end

-- ── Law 11 (warnings win): S13's per-part pass with the S30/S39 probe-plan test (G16) ───────────────
local LAW11_LOW = 4
local law11Own = setmetatable({}, { __mode = "k" }) -- own part -> { base, applied }
local liveWarnings = {}
local liveWarningFloor = nil

-- Phase 5 fix (frame time): each warning's plan attributes are read once per frame (they were read per part per
-- warning, several times a part), and a part whose plan circle reaches no warning's plan skips the law 11 probes. The
-- prefilter is off during a Studio review hold (pinned warnings are untagged) and for a warning with no origin.
local warnPlan = {} -- warning -> cached plan, rebuilt each frame
local warnFrozen = false
local function refreshWarnings()
	liveWarnings = CollectionService:GetTagged("EchowingCombatWarning")
	liveWarningFloor = nil
	table.clear(warnPlan)
	warnFrozen = Workspace:GetAttribute("ReactionFrozenAt") ~= nil
	for _, w in liveWarnings do
		local o = w:GetAttribute("WarningOrigin")
		local c = { o = if typeof(o) == "Vector3" then o else nil }
		if c.o then
			if w:GetAttribute("WarningShape") == "Lane" then
				local d = w:GetAttribute("WarningDirection") or Vector3.zAxis
				d = Vector3.new(d.X, 0, d.Z)
				c.lane = true
				c.d = if d.Magnitude >= 1e-3 then d.Unit else nil
				c.len = w:GetAttribute("WarningLength") or 0
				c.width = w:GetAttribute("WarningWidth") or 0
				c.reach = c.len + c.width
			else
				c.r = w:GetAttribute("WarningRadius") or 0
				c.inner = w:GetAttribute("WarningInner") or 0
				c.reach = c.r
			end
		end
		warnPlan[w] = c
	end
	local first = liveWarnings[1]
	if first then
		local o = warnPlan[first].o
		liveWarningFloor = if o then o.Y else first.Position.Y
	end
end

local function nearWarnings(pos, extent)
	if warnFrozen then
		return true
	end
	for _, c in warnPlan do
		if not c.o then
			return true
		end
		local dx, dz = pos.X - c.o.X, pos.Z - c.o.Z
		local lim = c.reach + extent + 4
		if dx * dx + dz * dz <= lim * lim then
			return true
		end
	end
	return false
end

local function insideWarningPlan(w, pos)
	local c = warnPlan[w]
	if not c then
		c = {}
		local o = w:GetAttribute("WarningOrigin")
		if typeof(o) == "Vector3" then
			c.o = o
			if w:GetAttribute("WarningShape") == "Lane" then
				local d = w:GetAttribute("WarningDirection") or Vector3.zAxis
				d = Vector3.new(d.X, 0, d.Z)
				c.lane, c.d = true, if d.Magnitude >= 1e-3 then d.Unit else nil
				c.len, c.width = w:GetAttribute("WarningLength") or 0, w:GetAttribute("WarningWidth") or 0
			else
				c.r, c.inner = w:GetAttribute("WarningRadius") or 0, w:GetAttribute("WarningInner") or 0
			end
		end
	end
	local o = c.o
	if not o then
		return false
	end
	local f = Vector3.new(pos.X - o.X, 0, pos.Z - o.Z)
	if c.lane then
		local d = c.d
		if not d then
			return false
		end
		local along = f:Dot(d)
		local across = math.abs(f:Dot(Vector3.new(-d.Z, 0, d.X)))
		return along >= 0 and along <= c.len and across <= c.width / 2
	end
	return f.Magnitude <= c.r and f.Magnitude >= c.inner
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

local function warningOpacity(position, anyHeight)
	local ok, k = pcall(Ground.WarningFactor, position, anyHeight)
	return if ok and type(k) == "number" then k else 1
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
	-- law 11 template fix (L14, 2 Dec): test against the live warning floor when it is higher than the cast's own
	if liveWarningFloor and liveWarningFloor > floorY then
		floorY = liveWarningFloor
	end
	local pos = part.Position
	if pos.Y < -1000 or not nearWarnings(pos, part.Size.Magnitude * 0.5) then
		return 1 -- parked in the pool, or no warning anywhere near
	end
	local f = 1
	if bottomOf(part) < floorY + LAW11_LOW then
		local cf, sz = part.CFrame, part.Size * 0.5
		f = law11Factor(part.Position, floorY)
		if f >= 1 then
			for _, c in { Vector3.new(sz.X, 0, sz.Z), Vector3.new(-sz.X, 0, sz.Z), Vector3.new(sz.X, 0, -sz.Z), Vector3.new(-sz.X, 0, -sz.Z),
				Vector3.new(0, sz.Y, 0), Vector3.new(0, -sz.Y, 0), Vector3.new(0, sz.Y * 0.5, 0), Vector3.new(0, -sz.Y * 0.5, 0) } do
				f = math.min(f, law11Factor(cf * c, floorY))
				if f < 1 then
					break
				end
			end
		end
	end
	return math.min(f, probeFactor(part))
end

local function law11Handle(h, floorY)
	if not h or h.released or not h.Part then
		return
	end
	if h.law11Applied == nil and h.transparency ~= nil and h.transparency >= 0.999 then
		return -- hidden, and no fade of ours to restore (Phase 5 fix: frame time)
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

local function law11Pass(cast)
	local floorY = cast.floorY or 0
	for _, h in cast.handles do
		law11Handle(h, floorY)
	end
	for _, part in cast.own do
		law11Part(part, floorY)
	end
end

-- Legacy-29 P2 (11 Dec): warnings win for every part left in the species folder outside a live cast's pass (r2 crowd:
-- one own "Part" stayed opaque in a warning for 9 samples while the per-cast passes were clean). Each frame with a live
-- warning, any drawn, opaque BasePart under the folder that no live cast or pool owns this frame and that the gate's
-- probe would count is faded to 0.35 of its opacity (once; it stays faded until something rewrites it).
local law11Seen = {}
local law11SweepNames = {}
-- Phase 5 fix (frame time): the folder's BaseParts are tracked as they come and go, not listed every frame
local folderParts = {}
local trackedFolder = nil
local function trackFolder(f)
	if trackedFolder == f then
		return
	end
	trackedFolder = f
	table.clear(folderParts)
	for _, d in f:GetDescendants() do
		if d:IsA("BasePart") then
			folderParts[d] = true
		end
	end
	f.DescendantAdded:Connect(function(d)
		if trackedFolder == f and d:IsA("BasePart") then
			folderParts[d] = true
		end
	end)
	f.DescendantRemoving:Connect(function(d)
		folderParts[d] = nil
	end)
end
local function law11Sweep(liveCasts, livePools)
	if not liveWarningFloor or not folder then
		return
	end
	trackFolder(folder)
	table.clear(law11Seen)
	for _, cast in liveCasts do
		if not cast.ended then
			for _, part in cast.own do
				law11Seen[part] = true
			end
			for _, h in cast.handles do
				if h.Part then
					law11Seen[h.Part] = true
				end
			end
		end
	end
	for _, pool in livePools do
		law11Seen[pool.disc], law11Seen[pool.rim] = true, true
		for _, b in pool.bubbles do
			law11Seen[b] = true
		end
	end
	for d in folderParts do
		if not law11Seen[d] and d.Transparency < 0.6 and d.Position.Y > -1000 and probeFactor(d) < 1 then
			d.Transparency = 1 - (1 - d.Transparency) * 0.35
			stats.law11Faded += 1
			local key = d:GetFullName()
			if not law11SweepNames[key] then
				law11SweepNames[key] = true
				stats.law11Swept = (stats.law11Swept or 0) + 1
			end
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

local function camPass(cast)
	for _, h in cast.handles do
		camHandle(h)
	end
	for _, part in cast.own do
		camPart(part)
	end
end

-- ── Folder and own parts (beast-form segments, crescents, cue rings) ─────────────────────────────────
local function getFolder()
	if folder and folder.Parent then
		return folder
	end
	folder = Workspace:FindFirstChild("InkwakeFx")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "InkwakeFx"
		folder.Parent = Workspace
	end
	return folder
end

local PARK = CFrame.new(0, -4096, 0)
local SHAPES = { disc = Enum.PartType.Cylinder, cyl = Enum.PartType.Cylinder, ball = Enum.PartType.Ball, block = Enum.PartType.Block, wedge = Enum.PartType.Wedge }

local function ownPart(cast, shape, material, color, extra)
	-- Own parts per cast (beast-form segments are own parts; one form alive at a time): 90 Full, 60 Reduced.
	local cap = (if qualityOf(cast) == "Reduced" then 60 else 90) + (extra or 0)
	if cast.ownCount >= cap then
		return nil
	end
	local list = partFree[shape]
	local part = list and table.remove(list)
	if not part then
		part = Instance.new("Part")
		part.Shape = SHAPES[shape] or Enum.PartType.Block
		part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
		part.Parent = getFolder()
	end
	part.TopSurface, part.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	part:SetAttribute("Shape", shape)
	part.Material = material or Enum.Material.Neon
	part.Color = color or OWN_DEFAULT_COLOR
	part.Transparency = 0
	part.LocalTransparencyModifier = 0 -- a recycled form part may carry the near-camera fade
	part.CFrame = PARK
	part.Size = Vector3.new(1, 1, 1)
	part.Reflectance = 0
	cast.ownCount += 1
	stats.ownParts += 1
	stats.peakOwnParts = math.max(stats.peakOwnParts, stats.ownParts)
	table.insert(cast.own, part)
	return part
end

local function freeOwn(cast)
	for _, part in cast.own do
		law11Own[part] = nil
		camClear(part)
		if part:GetAttribute("Shape") == "silhouette" then
			part:Destroy()
		else
			part.CFrame = PARK
			if part.Parent ~= folder then
				part.Parent = getFolder()
			end
			local shape = part:GetAttribute("Shape") or "block"
			partFree[shape] = partFree[shape] or {}
			table.insert(partFree[shape], part)
		end
		stats.ownParts -= 1
	end
	table.clear(cast.own)
	cast.ownCount = 0
end

-- ── Pool and flipbook wrappers ───────────────────────────────────────────────────────────────────
local function acquire(cast, name, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.lifetime = 120 -- leak guard only; endCast on the cast clock releases everything (G19)
	opts.cframe = opts.cframe or PARK
	local ok, h = pcall(Pool.Acquire, name, opts)
	if ok and h then
		table.insert(cast.handles, h)
		return h
	end
	return nil
end

local function burst(cast, library, effect, opts)
	opts.castId = cast.id
	opts.quality = qualityOf(cast)
	opts.speciesId = KIT_ID
	-- Phase 5 fix (camera): a big burst (InkBurst 50-56, EyeDrain 72) whose camera-facing cell would hold the camera
	-- inside it plays without its alpha-blended dark pass, so a black sheet never fills the screen over the enemy
	-- warnings (crowd pass: S28 Reduced frame). The emissive and core passes and the Q's sky grade still play.
	if (opts.size or 0) >= 30 and typeof(opts.at) == "Vector3" and not opts.passes then
		local cam = Workspace.CurrentCamera
		if cam and (cam.CFrame.Position - opts.at).Magnitude < opts.size * 0.5 + 2 then
			opts.passes = { "emissive", "core" }
			stats.camDarkDropped = (stats.camDarkDropped or 0) + 1
		end
	end
	local ok, h = pcall(Flip.Burst, library, effect, opts)
	return if ok then h else nil
end

-- A species burst with a shared stand-in drawn alongside until the species sheet exists (never instead of it).
local function speciesBurst(cast, effect, opts, fallback)
	local lib = Library[SPECIES_LIB]
	if lib and lib[effect] then
		return burst(cast, SPECIES_LIB, effect, opts)
	end
	if fallback then
		local f = table.clone(opts)
		return burst(cast, fallback[1], fallback[2], f)
	end
	return nil
end

local function stopFlip(h)
	if h then
		pcall(Flip.Stop, h)
	end
end

-- ── Scheduler ────────────────────────────────────────────────────────────────────────────────────
local function at(cast, time, fn)
	table.insert(cast.events, { at = time, fn = fn })
end

local function element(cast, update)
	table.insert(cast.elements, update)
end

local function rngFor(cast, salt)
	local seed = 0
	for i = 1, #tostring(cast.id) do
		seed = (seed * 31 + string.byte(tostring(cast.id), i)) % 2147483647
	end
	return Random.new(seed + (salt or 0))
end

-- ── Enemy lookup (same tag and attribute as EnemyReaction) ────────────────────────────────────────
local enemyById = {}
local function findEnemy(enemyId)
	local model = enemyById[enemyId]
	if model and model.Parent and model:GetAttribute("EnemyId") == enemyId then
		return model
	end
	for _, m in CollectionService:GetTagged(ENEMY_TAG) do
		local id = m:GetAttribute("EnemyId")
		if type(id) == "string" then
			enemyById[id] = m
		end
	end
	model = enemyById[enemyId]
	return if model and model.Parent then model else nil
end

local extentsCache = setmetatable({}, { __mode = "k" })
local function enemyTop(model)
	local ext = extentsCache[model]
	if not ext then
		local ok, size = pcall(model.GetExtentsSize, model)
		ext = if ok then size else Vector3.new(4, 5, 4)
		extentsCache[model] = ext
	end
	local ok, pivot = pcall(model.GetPivot, model)
	local p = if ok then pivot.Position else Vector3.zero
	return p, ext
end


-- (BONE_MAP, GROUP_MAP and GROUP_ORDER are in the head part.)

local function pitch(deg)
	return CFrame.Angles(rad(deg), 0, 0)
end

local function ang(x, y, z)
	return CFrame.Angles(rad(x or 0), rad(y or 0), rad(z or 0))
end

-- One arm's delta about its own rest axes (cephalopod kind convention): `lift` raises the arm about dir x up, `sweep`
-- swings it back toward +Z on both sides (negative reaches forward), mirrored by side.
local ARM_AXIS = {}
for n = 1, 4 do
	for _, s in { { "L", -1 }, { "R", 1 } } do
		local a = rad(ARM_AZ[n])
		local dir = Vector3.new(s[2] * math.sin(a), 0, -math.cos(a))
		ARM_AXIS[n .. s[1]] = { axis = dir:Cross(UP).Unit, sweepSign = -s[2] }
	end
end
local function armPose(out, n, side, lift, sweep, curl)
	local key = n .. side
	local a = ARM_AXIS[key]
	out["Arm" .. key] = CFrame.fromAxisAngle(a.axis, rad(lift)) * CFrame.Angles(0, rad(a.sweepSign * sweep), 0)
	if curl and curl ~= 0 then
		out["Tip" .. key] = CFrame.fromAxisAngle(a.axis, rad(curl))
	end
end
local function allArms(out, fn)
	for n = 1, 4 do
		for _, side in { "L", "R" } do
			local lift, sweep, curl = fn(n, side, if side == "L" then -1 else 1)
			armPose(out, n, side, lift, sweep, curl)
		end
	end
end

-- Pet performance on the rig: deltas per channel at cast time t, multiplied onto BodyPlanPose's drive (the profile's
-- interim cast pose stacks under it, G13). Joints that start each move (Decisions): M1 the siphon (it cocks up and
-- snaps forward on each jet; the front pair braces, the body recoils); E the arms (all eight rise overhead in the
-- anticipation, the front pairs pull the curtain down at the release); F the mantle (it sinks flat into its stain, arms
-- splayed on the floor, then erupts with all eight arms flung up and out); R the front arms (they reach forward and
-- haul back hand over hand while the body twists with the whirl); Q the mantle and every arm (it rears tall with the
-- arms raised and swirling, slams them down with the tentacles, then sinks as the sea drains).
local function performPet(cast, t)
	local info = cast.info
	local W, R, C, E = info.windupAt, info.releaseAt, info.contactAt, info.tailUntil
	local out = {}
	if t < W or t > E + 0.4 then
		return out
	end
	local slot = cast.slot
	local settle = 1 - ramp(t, E - 0.3, E + 0.35) -- everything eases back to rest over the tail's end
	if slot == "M1" then
		local beat = cast.beat or 1
		local load = ramp(t, W, R) * (1 - ramp(t, R, C))
		local snap = ramp(t, R - 0.03, R + 0.05) * (1 - ramp(t, C + 0.1, E)) * settle
		local big = if beat == 3 then 1.5 else 1
		local yaw = if beat == 2 then 18 else 0
		out.Body = CFrame.new(0, (0.25 * load + (if beat == 3 then 0.6 else 0) * load) * big, 0.35 * snap) * pitch(-8 * load * big + 10 * snap * big) * ang(0, yaw * snap, 0)
		out.Siphon = pitch(30 * load - 28 * snap) * ang(0, (beat == 2 and -15 or 0) * load + yaw * snap, 0)
		allArms(out, function(n, side, s)
			local front = if n <= 2 then 1 else 0
			local lift = front * (-10 * load + 6 * snap) + (1 - front) * (8 * load - 4 * snap) * big
			local sweep = front * (-8 * load + 6 * snap) + (1 - front) * (10 * snap)
			if beat == 3 and n >= 3 then
				lift += 25 * load * (1 - snap)
			end
			return lift, sweep, 10 * load - 12 * snap
		end)
	elseif slot == "E" then
		local raise = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.12))
		local pull = ramp(t, R - 0.08, R + 0.08) * (1 - ramp(t, C + 0.6, E)) * settle
		local wave = math.sin((t - W) * 9)
		out.Body = CFrame.new(0, 0.7 * raise, 0.2 * raise - 0.3 * pull) * pitch(-12 * raise + 14 * pull)
		out.Siphon = pitch(-15 * raise + 10 * pull)
		allArms(out, function(n, side, s)
			local front = if n <= 2 then 1 else 0.6
			local lift = (48 + 6 * wave * s) * raise * front - 12 * pull + 18 * pull * (1 - front)
			local sweep = -18 * raise * front - 22 * pull * front
			return lift, sweep, 30 * raise - 20 * pull
		end)
	elseif slot == "F" then
		local sink = ramp(t, W, R - 0.4) * (1 - ramp(t, C - 0.06, C + 0.02))
		local erupt = ramp(t, C - 0.06, C + 0.06) * (1 - ramp(t, C + 0.35, E)) * settle
		-- it sinks into its own shadow and stays under the floor while its stain crosses and its arms erupt under the
		-- pack; it surfaces again in the tail (return r1: the pet's body stood in the camera foreground at the held frame)
		local under = ramp(t, R - 0.45, R - 0.15) * (1 - ramp(t, E - 0.45, E - 0.05))
		out.Body = CFrame.new(0, -1.6 * sink + 1.4 * erupt * (1 - under) - 7.5 * under, 0) * pitch(6 * sink - 10 * erupt)
		out.Siphon = pitch(-20 * sink + 25 * erupt)
		allArms(out, function(n, side, s)
			return -10 * sink + 55 * erupt, 18 * sink - 8 * erupt, -14 * sink - 35 * erupt
		end)
	elseif slot == "R" then
		local reach = ramp(t, W, R - 0.05) * (1 - ramp(t, R - 0.05, R + 0.1))
		local haul = ramp(t, R - 0.05, C + 0.1) * (1 - ramp(t, C + 0.6, E)) * settle
		local hand = math.sin((t - R) * 16)
		local whirl = math.sin((t - W) * 7) * (reach + haul)
		out.Body = CFrame.new(0, 0.3 * reach, -0.4 * reach + 0.5 * haul) * pitch(10 * reach - 12 * haul) * ang(0, 22 * whirl, 0)
		out.Siphon = ang(0, -30 * whirl, 0)
		allArms(out, function(n, side, s)
			local front = if n <= 2 then 1 else 0.4
			local alt = if (n + (if side == "L" then 0 else 1)) % 2 == 0 then 1 else -1
			local lift = 16 * reach * front + 10 * haul * hand * alt * front
			local sweep = -30 * reach * front + (26 + 12 * hand * alt) * haul * front
			return lift, sweep, 20 * reach - 25 * haul
		end)
	elseif slot == "Q" then
		local rear = ramp(t, W, R - 0.1) * (1 - ramp(t, R + 0.9, R + 1.3))
		local slam = ramp(t, R + 0.85, R + 1.25) * (1 - ramp(t, R + 1.9, R + 2.3))
		local sinkDown = ramp(t, R + 2.0, R + 2.5) * settle
		local swirl = math.sin((t - W) * 5)
		out.Body = CFrame.new(0, 1.6 * rear - 0.6 * sinkDown, 0) * pitch(-14 * rear + 16 * slam) * ang(0, 14 * swirl * rear, 0)
		out.Siphon = pitch(-25 * rear + 20 * slam)
		allArms(out, function(n, side, s)
			local lift = (62 + 8 * swirl * s) * rear - 18 * slam - 8 * sinkDown
			local sweep = -10 * rear + 14 * slam
			return lift, sweep, -40 * rear + 30 * slam
		end)
	end
	return out
end

local function restWorld(bone)
	local parent = bone.Parent
	if parent and parent:IsA("Bone") then
		return restWorld(parent) * bone.CFrame
	end
	return (if parent and parent:IsA("BasePart") then parent.CFrame else CFrame.identity) * bone.CFrame
end

-- Bones of a plan rig with the same model-pivot basis PetController's setBone uses, so the deltas (model space)
-- compose onto whatever BodyPlanPose wrote this frame. Driven bones multiply; the rest are written absolutely and
-- reset when no cast poses them.
local function boneRigFor(model, species)
	local bones = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Bone") then
			bones[d.Name] = d
		end
	end
	if not bones.Body then
		return nil
	end
	local pivotInv = model:GetPivot():Inverse()
	local profile = BodyPlanPose.Has(species) and BodyPlanPose.Get(species) or nil
	local driven = {}
	for _, name in (profile and profile.drives) or {} do
		driven[name] = true
	end
	local rig = { kind = "bones", map = {}, scale = (profile and profile.Scale) or 1, touched = {}, bones = bones }
	for channel, targets in BONE_MAP do
		for _, target in targets do
			local bone = bones[target[1]]
			if bone then
				local basis = (pivotInv * restWorld(bone)).Rotation
				rig.map[channel] = rig.map[channel] or {}
				table.insert(rig.map[channel], { bone = bone, weight = target[2], basis = basis, inv = basis:Inverse(), driven = driven[target[1]] == true })
			end
		end
	end
	rig.socket = bones.CastOrigin or bones.Head
	rig.tail = { bones.TailBase, bones.TailArc, bones.TailTip }
	return rig
end

local function reposeBones(rig, deltas)
	local seen = {}
	for channel, d in deltas do
		for _, entry in rig.map[channel] or {} do
			local delta = if entry.weight == 1 then d else CFrame.identity:Lerp(d, entry.weight)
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

local rigCache = setmetatable({}, { __mode = "k" })

local function rigFor(model)
	local cached = rigCache[model]
	if cached ~= nil then
		return cached or nil
	end
	local articulation = model:FindFirstChild("Articulation")
	local art = model:FindFirstChild("BlockArt")
	if not articulation and model:FindFirstChildWhichIsA("Bone", true) then
		local boneRig = boneRigFor(model, model:GetAttribute("SpeciesId") or KIT_ID)
		rigCache[model] = boneRig or false
		return boneRig
	end
	if not articulation or not art or not model.PrimaryPart then
		rigCache[model] = false
		return nil
	end
	local groups = {}
	for _, pivot in articulation:GetChildren() do
		local motor = pivot:IsA("BasePart") and pivot:FindFirstChildWhichIsA("Motor6D")
		if motor and motor.Part1 == pivot then
			local pieces = {}
			local f = art:FindFirstChild(pivot.Name)
			for _, part in f and f:GetChildren() or {} do
				if part:IsA("BasePart") then
					table.insert(pieces, part)
				end
			end
			groups[pivot.Name] = { name = pivot.Name, pivot = pivot, parentPivot = motor.Part0, pieces = pieces }
		end
	end
	local rig = { kind = "groups", groups = groups, root = model.PrimaryPart }
	rigCache[model] = rig
	return rig
end

local function orderedGroups(rig)
	if rig.ordered then
		return rig.ordered
	end
	local ordered, seen = {}, {}
	local function visit(g)
		if seen[g] then
			return
		end
		for _, other in rig.groups do
			if other.pivot == g.parentPivot then
				visit(other)
			end
		end
		seen[g] = true
		local own = { g.pivot }
		for _, part in g.pieces do
			table.insert(own, part)
		end
		g.own = own
		table.insert(ordered, g)
	end
	for _, name in GROUP_ORDER do
		if rig.groups[name] then
			visit(rig.groups[name])
		end
	end
	for _, g in rig.groups do
		visit(g)
	end
	rig.ordered = ordered
	for _, g in ordered do
		for _, other in ordered do
			if other.pivot == g.parentPivot then
				g.parent = other
			end
		end
	end
	return ordered
end

local scratchParts, scratchFrames = {}, {}
local function repose(model, deltas)
	local rig = rigFor(model)
	if not rig then
		return
	end
	if rig.kind == "bones" then
		reposeBones(rig, deltas)
		return
	end
	-- Atlas fallback: channel deltas by group name, hierarchical, one BulkMoveTo.
	local byGroup = {}
	for channel, d in deltas do
		byGroup[GROUP_MAP[channel] or channel] = d
	end
	local ordered = orderedGroups(rig)
	local rootRot = rig.root.CFrame.Rotation
	local rootInv = rootRot:Inverse()
	local transforms = {}
	local n = 0
	for _, g in ordered do
		local parentT = g.parent and transforms[g.parent]
		local d = byGroup[g.name]
		local T = parentT
		if d then
			local pivot = g.pivot.Position
			local local_ = CFrame.new(pivot) * (rootRot * d * rootInv) * CFrame.new(-pivot)
			T = if parentT then parentT * local_ else local_
		end
		if T then
			transforms[g] = T
			for _, part in g.own do
				n += 1
				scratchParts[n] = part
				scratchFrames[n] = T * part.CFrame
			end
		end
	end
	if n == 0 then
		return
	end
	for i = #scratchParts, n + 1, -1 do
		scratchParts[i] = nil
		scratchFrames[i] = nil
	end
	Workspace:BulkMoveTo(scratchParts, scratchFrames, Enum.BulkMoveMode.FireCFrameChanged)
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

-- Hiding the pet while a beast form stands in for it: LocalTransparencyModifier on the client only, never a rig edit.
-- PetController writes its body's modifier every frame (arrival fade), so a hidden pet is hidden again each frame
-- after it (S04/S07 pattern), and restored once when no cast hides it.
local hiddenModels = setmetatable({}, { __mode = "k" }) -- model -> parts list
local function setModelHidden(model, hidden)
	local parts = hiddenModels[model]
	if hidden then
		if not parts then
			parts = {}
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") then
					table.insert(parts, d)
				end
			end
			hiddenModels[model] = parts
		end
		for _, p in parts do
			p.LocalTransparencyModifier = 1
		end
	elseif parts then
		for _, p in parts do
			if p.Parent then
				p.LocalTransparencyModifier = 0
			end
		end
		hiddenModels[model] = nil
	end
end

local function performPets()
	local started = os.clock()
	local owner = {}
	local hide = {}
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
				local t = clockOf(cast)
				if cast.hideFrom and t >= cast.hideFrom and t < (cast.hideTo or 0) then
					hide[model] = true
				end
			end
		end
	end
	local any = false
	for model, cast in owner do
		local deltas = performPet(cast, clockOf(cast))
		if next(deltas) then
			any = true
			repose(model, deltas)
		end
	end
	for model in hide do
		setModelHidden(model, true)
		stats.hiddenFrames += 1
	end
	for model in hiddenModels do
		if not hide[model] then
			setModelHidden(model, false)
		end
	end
	if any then
		local micros = (os.clock() - started) * 1e6
		stats.poseMicros += micros
		stats.poseFrames += 1
		stats.poseMaxMicros = math.max(stats.poseMaxMicros, micros)
	end
end

-- The cast socket: the pet's CastOrigin bone or the avatar's hand.
local function socketOf(cast)
	if cast.casterKind == "pet" then
		local model = cast.model or companion(cast.userId, cast.speciesId)
		cast.model = model
		if model then
			local rig = rigFor(model)
			local bone = rig and rig.kind == "bones" and rig.socket
			if bone then
				return bone.TransformedWorldCFrame.Position
			end
			local att = model:FindFirstChild("CastOrigin", true)
			if att and att:IsA("Attachment") then
				return att.WorldPosition
			end
			local ok, pivot = pcall(model.GetPivot, model)
			if ok then
				return pivot.Position + UP * 1.5
			end
		end
	else
		if PetController and PetController.GetSocket then
			local ok, s = pcall(PetController.GetSocket, cast.userId, "Hand", cast.speciesId)
			if ok and s then
				if typeof(s) == "Vector3" then
					return s
				elseif typeof(s) == "CFrame" then
					return s.Position
				elseif typeof(s) == "Instance" then
					if s:IsA("Attachment") then
						return s.WorldPosition
					elseif s:IsA("BasePart") then
						return s.Position
					elseif s:IsA("Bone") then
						return s.TransformedWorldCFrame.Position
					end
				end
			end
		end
		local owner = Players:GetPlayerByUserId(cast.userId)
		local hand = owner and owner.Character and (owner.Character:FindFirstChild("RightHand") or owner.Character:FindFirstChild("Right Arm"))
		if hand then
			return hand.Position
		end
	end
	return cast.casterFloor + UP * 2.5
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Beast forms
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- A form is a chain of rigid segments (own Parts) posed from the cast clock. Authored in studs at scale 1 in the form's
-- frame: origin on the floor under the body, facing -Z, +Y up, +X right. seg = { name, parent, joint = CFrame (in the
-- parent's joint frame; rest rotation included), centre = Vector3 (part centre from its own joint), size, shape,
-- role }. Roles colour the part: body jungle green studded brick, deep (belly and limbs), stripe rust, edge lime Neon
-- (lit edges), hot white-hot Neon (claws, horn, fangs, knuckles), tail rust and tail2 grey (the mongoose's own tail,
-- kept by every form), eye white-hot, horn ivory, mon/mon2 (the true mongoose's own grizzled grey and rust).
-- Each form's Model carries one Highlight with a dark moss outline (the brick world's dark outline shell, law 5).
local ROLE = {
	body = { ART.saturated, Enum.Material.Plastic, true },
	deep = { ART.deep, Enum.Material.Plastic, false },
	stripe = { ART.complement, Enum.Material.Plastic, false },
	edge = { ART.lime, Enum.Material.Neon, false },
	hot = { ART.core, Enum.Material.Neon, false },
	eye = { ART.core, Enum.Material.Neon, false },
	tail = { ART.complement, Enum.Material.Plastic, false },
	tail2 = { ART.grey, Enum.Material.Plastic, false },
	horn = { Color3.fromRGB(226, 196, 150), Enum.Material.SmoothPlastic, false },
	mon = { Color3.fromRGB(132, 124, 112), Enum.Material.Plastic, true },
	mon2 = { ART.complement, Enum.Material.Plastic, false },
}

local FORMS = {}

-- ── Legacy-29 P2 (11 Dec): kit segments for the tentacle chains and the R funnel strands ────────────────────
-- A segment stand-in answers the Part fields the chain code writes (Size, CFrame, Transparency, Color, Reflectance,
-- Parent) and fits a pooled BeamCylinder (capped, fluted tube; SmoothPlastic set after the acquire) to the same box,
-- so every curl, whip, coil and slam keeps its per-segment animation. `axis` names the old part's long axis: "X" for
-- the cylinder segments, "Z" for the strand slabs (wide X, thin Y). No hull outline: tentacle segments are parented to
-- the cast's ink Model so its violet Highlight rims them as before (handed back to the pool folder in endCast). The
-- pool refusing a mesh falls back to the old own part.
local KitSeg = {}
-- Phase 5 fix (frame time): every segment move of a frame goes out in one BulkMoveTo (segFlush in step(), after the
-- elements and before law 11 reads the parts), not one per segment; a resize under 1.5% on every axis is skipped.
local segQueue, segParts, segFrames = {}, {}, {}
local function segMove(h, target)
	h.Pivot = target
	if h._frames then
		segQueue[h] = true
	else
		h:PivotTo(target)
	end
end
local function segFlush()
	if #segParts > 0 and not next(segQueue) then
		Workspace:BulkMoveTo(segParts, segFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(segParts)
		table.clear(segFrames)
	end
	if next(segQueue) then
		for h in segQueue do
			if not h.released then -- a handle released before the flush is the pool's again: never move it
				h:_frames(segParts, segFrames)
			end
		end
		table.clear(segQueue)
		if #segParts > 0 then
			Workspace:BulkMoveTo(segParts, segFrames, Enum.BulkMoveMode.FireCFrameChanged)
			table.clear(segParts)
			table.clear(segFrames)
		end
	end
end
local function sizeClose(a, b)
	return b ~= nil and math.abs(a.X - b.X) <= 0.015 * b.X and math.abs(a.Y - b.Y) <= 0.015 * b.Y and math.abs(a.Z - b.Z) <= 0.015 * b.Z
end
local kitHome -- the pool's folder (where a fresh BeamCylinder is parented); segments go back there at endCast
local KIT_FIELDS = { Size = "_size", CFrame = "_cf", Transparency = "_t", Color = "_color", Reflectance = "_refl", Material = "_mat" }
KitSeg.__index = function(self, key)
	local f = KIT_FIELDS[key]
	if f then
		return rawget(self, f)
	elseif key == "Position" then
		return rawget(self, "_cf").Position
	elseif key == "Parent" then
		local h = rawget(self, "_h")
		return if h.released then nil else h.Part.Parent
	end
	return KitSeg[key]
end
KitSeg.__newindex = function(self, key, v)
	local h = rawget(self, "_h")
	if key == "Size" then
		rawset(self, "_size", v)
	elseif key == "CFrame" then
		rawset(self, "_cf", v)
		if h.released then
			return
		end
		-- Phase 5 fix (frame time): a parked segment is not moved again each frame, and a resize moves the mesh once
		-- (SetSize re-pivots to h.Pivot, so the target is written there first instead of a second PivotTo)
		if v == PARK then
			if not rawget(self, "_parked") then
				rawset(self, "_parked", true)
				segMove(h, PARK)
			end
			return
		end
		rawset(self, "_parked", false)
		local sz = rawget(self, "_size")
		local mcf, msz
		if rawget(self, "_axis") == "X" then
			mcf, msz = CFrame.fromMatrix(v.Position, v.YVector, v.XVector), Vector3.new(sz.Y, sz.X, sz.Z)
		else
			mcf, msz = CFrame.fromMatrix(v.Position, v.XVector, -v.ZVector), Vector3.new(sz.X, sz.Z, sz.Y)
		end
		local cur = rawget(self, "_msz")
		if not sizeClose(msz, cur) then
			rawset(self, "_msz", msz)
			if h._resize then
				h.Size = msz
				h:_resize()
			else
				h:SetSize(msz)
			end
			cur = msz
		end
		segMove(h, mcf * CFrame.new(MeshKit.PivotLocal("BeamCylinder", cur)))
	elseif key == "Transparency" then
		if rawget(self, "_t") == v and h.transparency == v then
			return -- unchanged (law 11 restores its own fade through h.transparency)
		end
		rawset(self, "_t", v)
		h:SetTransparency(v)
	elseif key == "Color" then
		rawset(self, "_color", v)
		if not h.released then
			h:SetColor(v)
		end
	elseif key == "Reflectance" then
		rawset(self, "_refl", v)
		if not h.released then
			h.Part.Reflectance = v
		end
	elseif key == "Material" then
		rawset(self, "_mat", v)
		if not h.released then
			h.Part.Material = v
		end
	elseif key == "Parent" then
		if not h.released then
			local cast = rawget(self, "_cast")
			cast.kitParented = cast.kitParented or {}
			if not cast.kitParented[h] then
				-- the pool's own folder, never an ink Model: a part the Director released and the pool handed back to this
				-- cast is still in the Model, and restoring it there at endCast destroyed it with the Model (final2 console:
				-- "Parent property of BeamCylinder is locked" aborting R and Q builds)
				cast.kitParented[h] = kitHome or h.Part.Parent
			end
			pcall(function()
				h.Part.Parent = v
			end)
		end
	else
		error("KitSeg: " .. tostring(key))
	end
end

local function kitSeg(cast, axis, shape, material, color, extra)
	local h = acquire(cast, "BeamCylinder", { material = Enum.Material.Neon, color = color, transparency = 1, outline = false, size = Vector3.one })
	if h and h.Part then
		local home = h.Part.Parent
		if home and home ~= folder and not (folder and home:IsDescendantOf(folder)) then
			kitHome = home -- the pool folder, learned from a fresh acquire
		end
		if not home and not pcall(function()
			h.Part.Parent = h.Part.Parent
		end) then
			h = nil -- a destroyed part handed out by the pool: draw the old part instead
		end
	end
	if not h then
		return ownPart(cast, shape, material, color, extra)
	end
	h.Part.Material = material
	h:SetTransparency(0)
	return setmetatable({ _h = h, _cast = cast, _axis = axis, _size = Vector3.one, _cf = PARK, _t = 0, _color = color, _refl = 0, _mat = material }, KitSeg)
end

-- ── Tentacles: Inkwake's construct ───────────────────────────────────────────────────────────────
-- A tentacle is a chain of `n` glossy ink-black cylinder segments, thick at the base and tapering to a thin tip, the
-- chain bending progressively (more toward the tip: an S or a hook with the tip curled). Its suckers are two rows of
-- small cyan rings on the INNER side of the curl only (-Z of its base frame), turned a little toward the camera so the
-- row reads in profile. The cast's tentacles share one Model with one light-violet outline Highlight: the lighter rim on
-- the glossy dark body (return r1, 3 Dec: the straight stacked blocks with cyan dots read as pillars and bead columns).
local RIM_COLOR = Color3.fromRGB(132, 114, 206) -- rw04: brighter, so the rim reads on the night sea
local function inkModel(cast)
	if cast.inkModel and cast.inkModel.Parent then
		return cast.inkModel
	end
	local model = Instance.new("Model")
	model.Name = "Tentacles"
	model.Parent = getFolder()
	local hl = Instance.new("Highlight")
	hl.FillTransparency = 1
	hl.OutlineColor = RIM_COLOR
	hl.OutlineTransparency = 0.05
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Adornee = model
	hl.Parent = model
	cast.models = cast.models or {}
	table.insert(cast.models, model)
	cast.inkModel = model
	return model
end

-- n segments, `length` long and `width` thick at the base (studs at scale 1); `suckers` cyan rings in two rows (pairs
-- spread from the second segment to the last-but-one); `cores` white-hot centres on the first suckers (the hero's white).
local function newTentacle(cast, n, length, width, suckers, extra, cores)
	local model = inkModel(cast)
	local tn = { n = n, len = length, w = width, segs = {}, suckers = {}, cast = cast }
	for i = 1, n do
		local p = kitSeg(cast, "X", "cyl", Enum.Material.SmoothPlastic, if i >= n - 1 then ART.sheen else ART.ink, extra)
		if p then
			p.Reflectance = 0.06 -- glossy; a high reflectance mirrors the daylight sky (Studio r01)
			p.Parent = model
		end
		tn.segs[i] = p or false
	end
	local pairs_ = math.max(1, math.ceil(suckers / 2))
	for j = 1, suckers do
		local p = ownPart(cast, "cyl", Enum.Material.Neon, if j % 4 >= 2 then ART.lime else ART.saturated, extra)
		local c = (cores ~= nil and j <= cores) and ownPart(cast, "cyl", Enum.Material.Neon, ART.core, extra) or nil
		if p then
			p.Parent = model
			if c then
				c.Parent = model
			end
			local pr = math.ceil(j / 2)
			tn.suckers[j] = {
				part = p,
				core = c,
				row = if j % 2 == 1 then -1 else 1,
				seg = math.clamp(math.floor(1.5 + (pr - 0.5) / pairs_ * (n - 2)), 1, n),
			}
		end
	end
	stats.tentacles += 1
	return tn
end

local function hideTentacle(tn)
	if not tn or tn.parked then
		return -- Phase 5 fix (frame time): parked once, not every frame it stays hidden
	end
	tn.parked = true
	for _, p in tn.segs do
		if p then
			p.CFrame = PARK
		end
	end
	for _, sk in tn.suckers do
		sk.part.CFrame = PARK
		if sk.core then
			sk.core.CFrame = PARK
		end
	end
end

-- Shape a tentacle's curl: `pow` concentrates the bend toward the tip (1 = even arc, 1.5-2.5 = a progressive hook with
-- a curled tip), `lean0` bends its root the other way first (an S).
local function shapeTentacle(tn, pow, lean0)
	local ws, sum = {}, 0
	for i = 1, tn.n do
		ws[i] = ((i - 0.5) / tn.n) ^ pow
		sum += ws[i]
	end
	for i = 1, tn.n do
		ws[i] /= sum
	end
	tn.weights, tn.lean0 = ws, lean0 or 0
	return tn
end

-- Pose a tentacle from `base` (its foot, +Y up the tentacle, -Z its inner face: the side it curls toward). `curl` is
-- the total bend in radians, `wave` a travelling whip ripple, `s` the scale (0 hides), `fade` the opacity. Returns the
-- tip frame.
local function drawTentacle(tn, base, curl, wave, s, fade, t)
	if not tn or s <= 0.02 or fade <= 0 then
		hideTentacle(tn)
		return nil
	end
	tn.parked = false
	local n = tn.n
	local segLen = tn.len * s / n
	local cf = base
	local frames = {}
	for i = 1, n do
		local u = (i - 1) / math.max(1, n - 1)
		-- tn.taper (Q, return r2): a thick base thinning fast, then a long thin whip (1 - 0.86 u^taper); default linear
		local w = math.max(0.22, tn.w * s * (if tn.taper then 1 - 0.86 * u ^ tn.taper else 1 - 0.8 * u))
		local bend = (if tn.weights then curl * tn.weights[i] + (if i == 1 then tn.lean0 else 0) else curl / n)
			+ (wave or 0) * 0.16 * (0.4 + u) * math.sin((t or 0) * 9 - i * 0.9)
		cf = cf * CFrame.Angles(-bend, 0, 0)
		frames[i] = { cf = cf, w = w }
		local p = tn.segs[i]
		if p then
			-- a cylinder along the segment (its axis is X), overlapping its neighbours so the bend shows no gap
			p.Size = Vector3.new(segLen + w * 0.55, w, w)
			p.CFrame = cf * CFrame.new(0, segLen * 0.5, 0) * CFrame.Angles(0, 0, rad(90))
			p.Transparency = 1 - fade
		end
		cf = cf * CFrame.new(0, segLen, 0)
	end
	local cam = cameraPos()
	for _, sk in tn.suckers do
		local f = frames[sk.seg]
		if f then
			local mid = f.cf * CFrame.new(0, segLen * 0.5, 0)
			-- turn the inner face toward the camera's side of the arm (the near row shows; the far row peeks past it)
			local camS = if (cam - mid.Position):Dot(mid.RightVector) >= 0 then 1 else -1
			local face = mid * CFrame.Angles(0, sk.row * rad(26) - camS * rad(34), 0)
			local d = math.max(0.3, f.w * (tn.suckerScale or 0.52)) -- optional per-move scale (Q r2f)
			-- Phase 5 fix (frame time): sizes and opacity written only when they change; moves join the segment batch
			if sk.d ~= d then
				sk.d = d
				sk.part.Size = Vector3.new(0.14, d, d)
				if sk.core then
					sk.core.Size = Vector3.new(0.18, d * (tn.coreScale or 0.62), d * (tn.coreScale or 0.62))
				end
			end
			table.insert(segParts, sk.part)
			table.insert(segFrames, face * CFrame.new(0, 0, -f.w * 0.5) * CFrame.Angles(0, rad(90), 0))
			if sk.part.Transparency ~= 1 - fade then
				sk.part.Transparency = 1 - fade
			end
			if sk.core then
				table.insert(segParts, sk.core)
				table.insert(segFrames, face * CFrame.new(0, 0, -f.w * 0.5 - 0.06) * CFrame.Angles(0, rad(90), 0))
				if sk.core.Transparency ~= 1 - fade then
					sk.core.Transparency = 1 - fade
				end
			end
		end
	end
	return cf
end

-- A standing frame at `pos`: inner face (-Z) along flat `facing`, the whole tentacle tilted `leanAng` radians toward
-- flat `leanDir` (so its curl plane and its lean are independent: curl in profile to the camera, lean toward a target).
local function standFrame(pos, facing, leanDir, leanAng)
	local rot = CFrame.lookAt(Vector3.zero, unitFlat(facing, Vector3.new(0, 0, -1)))
	if leanDir and leanAng and leanAng ~= 0 then
		local axis = UP:Cross(unitFlat(leanDir, Vector3.new(0, 0, -1)))
		if axis.Magnitude > 1e-3 then
			rot = CFrame.fromAxisAngle(axis.Unit, leanAng) * rot
		end
	end
	return CFrame.new(pos) * rot
end

-- The flat direction across the camera's view at `pos`, signed toward `toward` (a curl in this plane reads in profile).
local function acrossView(pos, toward)
	local lat = right(unitFlat(pos - cameraPos(), Vector3.new(0, 0, -1)))
	if toward and lat:Dot(toward) < 0 then
		lat = -lat
	end
	return lat
end

-- Size in and out: 0 before `inAt`, outBack to 1 over `dur`, back down to 0 after `outAt`.
local function shiftScale(t, inAt, outAt, dur)
	if t < inAt then
		return 0
	end
	local up = outBack(lin(t, inAt, inAt + (dur or 0.12)))
	if outAt and t > outAt then
		up *= 1 - smooth(lin(t, outAt, outAt + (dur or 0.12)))
	end
	return math.max(0, up)
end
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Shared pieces
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function look(pos, facing)
	return CFrame.lookAt(pos, pos + unitFlat(facing))
end

-- Turn a flat direction by `deg` toward its right (FootprintTokens.Turn convention).
local function turnFlat(d, deg)
	local a = rad(deg)
	return (d * math.cos(a) + right(d) * math.sin(a)).Unit
end

-- A pooled mesh in the species palette with the slate outline shell.
local function mesh(cast, name, color, material, size)
	return acquire(cast, name, { material = material or Enum.Material.Neon, color = color, transparency = 0, outline = true, outlineColor = ART.dark, size = size })
end

-- A pooled translucent haze (no outline): the deep palette haze behind a glowing water hero (law 5).
local function haze(cast, name, size)
	return acquire(cast, name, { material = Enum.Material.SmoothPlastic, color = ART.dark, transparency = 0.45, outline = false, size = size })
end

local function hide(h)
	if h and not h.released then
		h:PivotTo(PARK)
	end
end

local function partTimes(cast)
	local list = {}
	-- Studio (2 Dec): the payload's parts carry only `token`; each part's placed footprint is the kit footprint's
	-- `parts[index]` (MULTI) or the kit footprint itself (single shape), so attach it here.
	local kfp = cast.fp
	for _, p in cast.parts do
		if type(p.at) == "number" then
			if p.footprint == nil and type(kfp) == "table" then
				p.footprint = if kfp.kind == "multi" and kfp.parts then kfp.parts[p.index] else kfp
			end
			table.insert(list, p)
		end
	end
	table.sort(list, function(a, b)
		return a.at < b.at
	end)
	return list
end

-- An upright crescent arch across `facing` at `pos` (CrescentThick/Thin sized chord x thickness x height).
local function archFrame(pos, facing)
	return look(pos, facing) * CFrame.Angles(rad(90), 0, 0)
end

-- The avatar caster's live floor point (its root). nil for pet casts or a missing root.
local function liveCasterFloor(cast)
	if cast.casterKind == "pet" then
		return nil
	end
	local owner = Players:GetPlayerByUserId(cast.userId)
	local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	return Vector3.new(root.Position.X, cast.floorY, root.Position.Z)
end

-- The caster's current floor point (pet: its model pivot; avatar: its root), or the acceptance floor.
local function casterNow(cast)
	local live = liveCasterFloor(cast)
	if live then
		return live
	end
	local model = cast.model
	if model and model.Parent then
		local ok, pivot = pcall(model.GetPivot, model)
		if ok then
			return Vector3.new(pivot.Position.X, cast.floorY, pivot.Position.Z)
		end
	end
	return cast.casterFloor
end

-- A white-hot cyan flash at a contact: a Neon core ball snapping open over 0.06 s and gone by 0.3 s, over a cyan
-- ImpactFlash (the brightest 5% sits on the contact).
local function inkFlash(cast, pos, size)
	burst(cast, "Impact", "ImpactFlash", { at = pos, size = size * 1.4, color = { emissive = ART.saturated } })
	-- retrofit G03: the white-hot core is a Neon SphereShell (orbs class); the Neon ball is the fallback
	local shell = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = ART.core, transparency = 1, outline = false, size = Vector3.one })
	local core = if shell then nil else ownPart(cast, "ball", Enum.Material.Neon, ART.core)
	if not core and not shell then
		return
	end
	local t0 = clockOf(cast)
	element(cast, function(t)
		local a = lin(t, t0, t0 + 0.06)
		local fade = 1 - lin(t, t0 + 0.1, t0 + 0.3)
		if fade <= 0 then
			if shell then
				shell:SetTransparency(1)
				shell:PivotTo(PARK)
			else
				core.CFrame = PARK
			end
			return false
		end
		local d = size * 0.45 * (0.4 + 0.6 * outBack(a))
		if shell then
			shell:SetSize(Vector3.one * d)
			shell:PivotTo(CFrame.new(pos))
			shell:SetTransparency(1 - fade)
		else
			core.Size = Vector3.one * d
			core.CFrame = CFrame.new(pos)
			core.Transparency = 1 - fade
		end
		return true
	end)
end

-- Retrofit F2 (8 Dec): the shared soft-volume helper. One field per cast, flushed in step() after the elements and
-- ended in endCast. It carries the liquid class: the M1 blobs (Soft.Glob) and the E curtain (Soft.Pour).
local softModule = controllers:FindFirstChild("AbilitySoftVolume")
local Soft = softModule and require(softModule)
local function softField(cast)
	if cast.soft == nil then
		cast.soft = false
		if Soft and Soft.Ready() then
			cast.soft = Soft.New({ castId = cast.id, quality = qualityOf(cast), speciesId = KIT_ID, floorY = cast.floorY, library = SPECIES_LIB,
				hotTint = ART.saturated, onError = function(err)
					warn("[S28] soft: " .. tostring(err))
				end })
		end
	end
	return cast.soft or nil
end

-- A lobbed ink blob, arcing from `from` (looked up at `t0`) to `to` over [t0, t1] at `arc` studs high. Retrofit F2: a
-- glossy ink SphereShell core that sheds a dense ink trail with a cyan glint (Soft.Glob); the plain-ball blob below is
-- the path when the shared helper is absent.
local function blobBalls(cast, fromFn, to, t0, t1, size, arc)
	local body = ownPart(cast, "ball", Enum.Material.SmoothPlastic, ART.ink)
	local glint = ownPart(cast, "ball", Enum.Material.Neon, ART.saturated)
	local drops = {}
	if qualityOf(cast) ~= "Reduced" then
		for i = 1, 3 do
			drops[i] = ownPart(cast, "ball", Enum.Material.SmoothPlastic, ART.ink)
		end
	end
	if body then
		body.Reflectance = 0.25
	end
	local from
	element(cast, function(t)
		if t < t0 or t > t1 + 0.02 then
			for _, p in { body, glint, table.unpack(drops) } do
				if p then
					p.CFrame = PARK
				end
			end
			return t < t1 + 0.02
		end
		from = from or fromFn()
		local function at_(u)
			u = math.clamp(u, 0, 1)
			return from:Lerp(to, u) + UP * (arc * 4 * u * (1 - u))
		end
		local u = lin(t, t0, t1)
		local p = at_(u)
		if body then
			body.Size = Vector3.one * size
			body.CFrame = CFrame.new(p)
		end
		if glint then
			glint.Size = Vector3.one * size * 0.35
			glint.CFrame = CFrame.new(p + UP * size * 0.3 + (cameraPos() - p).Unit * size * 0.3)
		end
		for i, d in drops do
			if d then
				d.Size = Vector3.one * size * (0.55 - i * 0.12)
				d.CFrame = CFrame.new(at_(u - i * 0.09))
			end
		end
		return true
	end)
end

local function blob(cast, fromFn, to, t0, t1, size, arc)
	local field = softField(cast)
	if not field then
		return blobBalls(cast, fromFn, to, t0, t1, size, arc)
	end
	local core = acquire(cast, "SphereShell", { material = Enum.Material.SmoothPlastic, color = ART.cloud, transparency = 0, outline = false,
		size = Vector3.one * size })
	local shine = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = ART.saturated, transparency = 0, outline = false,
		size = Vector3.one * size * 0.34 })
	local glob = Soft.Glob(field, { colour = ART.ink, size = size, core = core, shine = shine, glint = ART.saturated })
	local from
	element(cast, function(t)
		if t < t0 or t > t1 + 0.02 then
			Soft.GlobHide(glob)
			return t < t1 + 0.02
		end
		from = from or fromFn()
		local u = lin(t, t0, t1)
		Soft.GlobPlace(glob, from:Lerp(to, u) + UP * (arc * 4 * u * (1 - u)), size, 1)
		return true
	end)
end

-- A splat at the floor: the InkSplat bake (dark crown, cyan glints), a cyan flash, and a ring of glossy droplets.
local function splat(cast, pos, size)
	inkFlash(cast, pos + UP * 1.5, size * 0.5)
	speciesBurst(cast, "InkSplat", { at = pos, size = size * 4, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
end

-- A tentacle that bursts up out of the floor at `base` (frame: +Y up, -Z its inner face), grows to full size over
-- `rise` from `born`, whips its curl from `c0` to `c1` by `peak`, holds until `fallAt` and sinks back into the ink by
-- `goneAt`. `lean` tilts it (radians, toward its inner face).
local function tentacleRise(cast, tn, baseFn, born, rise, peak, c0, c1, wave, fallAt, goneAt, lean)
	element(cast, function(t)
		if t < born or t > goneAt then
			hideTentacle(tn)
			return t < goneAt
		end
		local grow = outBack(lin(t, born, born + rise))
		local sinkU = smooth(lin(t, fallAt, goneAt))
		local s = grow * (1 - 0.85 * sinkU)
		-- the whip: the curl overshoots and settles (outBack), the tip lashing past its rest curl
		local curl = c0 + (c1 - c0) * outBack(lin(t, born, peak))
		local base = baseFn(t) * CFrame.Angles(-(lean or 0), 0, 0) * CFrame.new(0, -tn.len * 0.35 * sinkU, 0)
		drawTentacle(tn, base, curl, wave, s, 1 - smooth(lin(t, goneAt - 0.15, goneAt)), t)
		return true
	end)
end

-- An upright base frame on the floor at `pos` whose inner face (-Z) looks along flat `facing`.
local function footFrame(pos, facing)
	return CFrame.lookAt(pos, pos + unitFlat(facing))
end

-- ── Soft ink (owner rule 3 Dec, hard and soft heroes): liquid masses are Niagara volumes over a dark core ──────────
-- A volume is the soft-matter AbilityFlipbookPlayer's Player.Volume on one of the species bakes (at least two sheets:
-- the dark body and a lit pass), `hero = true` where it is the move's hero so the gate counts it. The baked passes are
-- mid grey, so the ink tint is lifted ~1.5x over the wanted ink. `straight` keeps the sprites upright (pouring streaks).
-- Every volume is ended on the cast clock by endCast (its live particles play out).
local INK_TINT = Color3.fromRGB(34, 28, 58)
local function inkVolume(cast, effect, opts, straight)
	local lib = Library[SPECIES_LIB]
	if not (Flip.Volume and lib and lib[effect]) then
		return nil
	end
	opts.castId, opts.quality, opts.speciesId = cast.id, qualityOf(cast), KIT_ID
	-- the player builds Speed = NumberRange(rise * 0.6, rise), invalid for a negative rise: pour down by direction
	local fall = (opts.rise or 0) < 0
	if fall then
		opts.rise = -opts.rise
	end
	local ok, h = pcall(Flip.Volume, SPECIES_LIB, effect, opts)
	if not ok then
		warn("[S28] volume: " .. tostring(h))
		return nil
	end
	if not h or #h.emitters == 0 then
		return nil
	end
	if fall then
		for _, e in h.emitters do
			e.EmissionDirection = Enum.NormalId.Bottom
		end
	end
	if straight then
		for _, e in h.emitters do
			e.Rotation = NumberRange.new(-6, 6)
			e.RotSpeed = NumberRange.new(0, 0)
		end
	end
	cast.vols = cast.vols or {}
	table.insert(cast.vols, h)
	stats.volumes = (stats.volumes or 0) + 1
	return h
end

local M = {}

-- Followers diving with a manual F (model -> true): hidden each frame after performPets (render step Character + 3).
local diveHide = {}
local diveParts = setmetatable({}, { __mode = "k" }) -- model -> its BaseParts (Phase 5 fix: listed once)

-- ── M1 Siphon drop: three siphon jets, each lobbing a blob that splats into a pool and grows a tentacle ─────────────
M.M1 = function(cast)
	local k = cast.k
	local beat = cast.beat or 1
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp
	local reduced = qualityOf(cast) == "Reduced"
	local srcFn = function()
		return socketOf(cast)
	end
	local origin = fp.origin or (cast.casterFloor + dir * 16)
	local splatAt
	if fp.kind == "lane" then
		splatAt = origin + (fp.direction or dir) * ((fp.length or 42.5) * 0.5)
	else
		splatAt = origin
	end
	splatAt = Vector3.new(splatAt.X, cast.floorY, splatAt.Z)
	-- every tentacle curls across the camera's view (a curl toward the camera reads as a straight column: return r1)
	local across = acrossView(splatAt, right(dir))
	if beat == 1 then
		-- Beat 1: one blob lobbed onto the D-S; one tentacle whips up out of the splat, thick at the base, tapering,
		-- its tip lashing over into a hook (seen in profile), leaning a little toward the target.
		blob(cast, srcFn, splatAt + UP * 0.8, R, C, 2.6, 7)
		local tn = shapeTentacle(newTentacle(cast, if reduced then 5 else 8, 18, 3.9, if reduced then 2 else 6, nil, if reduced then 1 else 2), 1.7, -0.3)
		tentacleRise(cast, tn, function()
			return standFrame(splatAt, across, dir, rad(10))
		end, C, 0.12, C + 0.24, -0.9, 4.0, 0.9, E - 0.22, E - 0.02, 0)
		at(cast, C, function()
			splat(cast, splatAt, 6)
		end)
	elseif beat == 2 then
		-- Beat 2: a pressurised jet: seven blobs stream down the short lane on its sweep; the tentacle rises mid-lane and
		-- lashes sideways across it in an S.
		local n = if reduced then 3 else 7
		local len = fp.length or 42.5
		for i = 1, n do
			local d = (i - 0.5) / n
			blob(cast, srcFn, splatAt + (fp.direction or dir) * (len * (d - 0.5) * 0.6) + UP * 0.8, R + (i - 1) * 0.018, C + (i - 1) * 0.02, 1.9 - 0.08 * i, 3)
		end
		local tn = shapeTentacle(newTentacle(cast, if reduced then 5 else 8, 15, 3.0, if reduced then 2 else 6, nil, if reduced then 1 else 2), 1.4, -0.7)
		local side = right(dir)
		tentacleRise(cast, tn, function(t)
			local sway = math.sin((t - C) * 11)
			return standFrame(splatAt, side * (0.6 + 0.4 * sway) - dir * 0.2, side, rad(8) * sway)
		end, C + 0.02, 0.1, C + 0.3, -0.6, 3.0, 1.6, E - 0.22, E - 0.02, 0)
		at(cast, C + 0.02, function()
			splat(cast, splatAt, 6)
		end)
	else
		-- Finisher (ERUPT): a big blob lands 20 ahead; a thick tentacle erupts and curls into a spiral (profile to the
		-- camera), two smaller ones beside it, all three leaning toward the target. No crown or disc (return r1).
		blob(cast, srcFn, splatAt + UP * 1.2, R, C, 3.6, 10)
		local main = shapeTentacle(newTentacle(cast, if reduced then 6 else 9, 25, 6.0, if reduced then 2 else 8, nil, if reduced then 1 else 2), 2.2, -0.25)
		tentacleRise(cast, main, function()
			return standFrame(splatAt, across, dir, rad(16))
		end, C, 0.13, C + 0.32, 0.2, 6.2, 0.4, E - 0.25, E - 0.02, 0)
		if not reduced then
			for _, sgn in { -1, 1 } do
				local tn = shapeTentacle(newTentacle(cast, 6, 14, 3.0, 4, nil, 0), 1.8, -0.3)
				local p = splatAt + right(dir) * (sgn * 5.5) - dir * 1.5
				tentacleRise(cast, tn, function()
					return standFrame(p, -across * sgn, dir, rad(24))
				end, C + 0.05, 0.12, C + 0.3, 0.2, 3.6, 0.8, E - 0.28, E - 0.04, 0)
			end
		end
		at(cast, C, function()
			splat(cast, splatAt, 9)
			speciesBurst(cast, "InkBurst", { at = splatAt, size = 34, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		end)
	end
end

-- ── E Brine curtain: a 26-tall curtain of ink pours down from nothing and sweeps the lane ────────────────────────
M.E = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local walk = parts[1] or { at = C, endsAt = C + 1.0, footprint = cast.fp }
	local wfp = walk.footprint or cast.fp
	local lane = (wfp and wfp.length) or 95
	local width = math.min(26, ((wfp and wfp.width) or 26)) * 0.96 -- inside the lane (law 10)
	local o = Vector3.new(((wfp and wfp.origin) or cast.casterFloor).X, cast.floorY, ((wfp and wfp.origin) or cast.casterFloor).Z)
	local reduced = qualityOf(cast) == "Reduced"
	local H = 26
	local YAW = 40 -- three-quarter to the lane, never square to the camera (return r1: a flat face-on rectangle)
	local face = turnFlat(dir, YAW)
	local pourFrom = W + (R - W) * 0.2
	local we = walk.endsAt or (walk.at + 1.0)
	local function wallAt(t)
		local u = lin(t, walk.at, we)
		return o + dir * (11 + (lane - 17) * smooth(u))
	end
	local rng = rngFor(cast, 28)
	-- The curtain body is SOFT (owner rule 3 Dec, hard and soft heroes; return r2 21:00): ink streams are a locked
	-- InkCurtain volume (dark pouring streaks + cyan emissive rings, two sheets) riding the moving curtain, pouring down
	-- from its top during the anticipation, over one dark WaveCurl core (55% of the height, 58% of the width). The block
	-- streams, ball drips and Neon spray beads are gone (plain primitives); the splashing foot is the InkSplat bakes.
	local vol = nil
	local volFilled = false
	local core = mesh(cast, "WaveCurl", ART.ink, Enum.Material.SmoothPlastic, Vector3.new(width * 0.58, H * 0.55, 7))
	-- Chromatophore rings pulsing through the sheet: a cyan Neon disc with an ink disc in front (a ring).
	local rings = {}
	for i = 1, (if reduced then 4 else 8) do
		local ringP = ownPart(cast, "cyl", Enum.Material.Neon, if i % 2 == 0 then ART.lime else ART.saturated)
		local hole = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.ink)
		if ringP then
			table.insert(rings, { ring = ringP, hole = hole, x = (rng:NextNumber() - 0.5) * width * 0.8, y = rng:NextNumber(4, H - 7), ph = rng:NextNumber(0, 6) })
		end
	end
	local function parkAll()
		hide(core)
		if vol then
			Soft.PourPark(vol)
		end
		for _, r in rings do
			r.ring.CFrame = PARK
			if r.hole then
				r.hole.CFrame = PARK
			end
		end
	end
	element(cast, function(t)
		if t < pourFrom or t > E then
			parkAll()
			return t < E
		end
		local p = wallAt(t)
		local collapse = smooth(lin(t, we - 0.05, we + 0.35))
		local fade = 1 - lin(t, we + 0.25, E - 0.05)
		local frame = look(p, face) -- the sheet's plane turned YAW off square: the camera sees its +Z face at a slant
		-- the volume: its box pours from the top to the floor in the anticipation, rides the curtain, sinks in the collapse
		local pour = smooth(lin(t, pourFrom, R + 0.05))
		local topY = H * (1 - collapse)
		local botY = topY * (1 - pour)
		local hh = math.max(1, topY - botY)
		if not vol then
			-- retrofit F2: the shared liquid pour (the same numbers as the inline volume it replaces)
			local field = softField(cast)
			vol = if field
				then Soft.Pour(field, { sheet = "InkCurtain", colour = INK_TINT, glow = ART.saturated, cell = if reduced then 24 else 20,
					life = 1.0, fall = 6, reserve = if reduced then 50 else 120 })
				else nil
		end
		if vol and vol.holder then
			local f = partFactor(vol.holder, cast.floorY)
			Soft.PourSet(vol, frame * CFrame.new(0, botY + hh * 0.5, 0), Vector3.new(width * 1.08, hh, 4), 115 * fade * (1 - collapse) * f)
			if not volFilled and t >= pourFrom + 0.12 then
				volFilled = true
				Soft.PourFill(vol, if reduced then 14 else 40) -- the first fill: the top of the sheet appears at once
			end
		end
		local shown = smooth(lin(t, R - 0.1, R + 0.1)) * (1 - collapse) * fade
		-- the dark core shows 0.12 s after the ink, inside the volume (its outline covered by the streams)
		local cs = smooth(lin(t, pourFrom + 0.12, R + 0.1)) * (1 - collapse) * fade
		if core then
			if cs <= 0.03 then
				hide(core)
			else
				core:SetSize(Vector3.new(width * 0.58, H * 0.55 * cs, 7))
				core:PivotTo(frame * CFrame.new(0, 0, 1))
			end
		end
		for _, r in rings do
			local pulse = 0.5 + 0.5 * math.sin(t * 7 - r.x * 0.25 + r.ph)
			local d = (1.6 + 2.0 * pulse) * shown
			if d <= 0.1 then
				r.ring.CFrame = PARK
				if r.hole then
					r.hole.CFrame = PARK
				end
			else
				local y = r.y * (1 - collapse) - ((t * 2 + r.ph) % 3) -- the rings ride down with the flow
				r.ring.Size = Vector3.new(0.12, d, d)
				r.ring.CFrame = frame * CFrame.new(r.x, y, 1.75) * CFrame.Angles(0, rad(90), 0)
				r.ring.Transparency = 0
				if r.hole then
					r.hole.Size = Vector3.new(0.14, d * 0.62, d * 0.62)
					r.hole.CFrame = frame * CFrame.new(r.x, y, 1.82) * CFrame.Angles(0, rad(90), 0)
					r.hole.Transparency = 0
				end
			end
		end
		return t < E
	end)
	-- Niagara: the InkCurtain volume above is the pouring sheet (it replaces the old loop burst); splats kick off its foot
	-- along the lane.
	at(cast, we + 0.1, function()
		if vol then
			Soft.PourEnd(vol)
		end
	end)
	local n = if reduced then 3 else 7
	local rgtF = right(face)
	for i = 0, n - 1 do
		at(cast, walk.at + i * (we - walk.at) / n, function()
			local p = wallAt(clockOf(cast))
			speciesBurst(cast, "InkSplat", { at = p + rgtF * ((i % 3 - 1) * width * 0.3), size = 30, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SkidDust" })
		end)
	end
	-- Source: a flash at the cast socket (pet CastOrigin bone / avatar hand) at the release.
	at(cast, R, function()
		inkFlash(cast, socketOf(cast), 4)
	end)
	at(cast, we, function()
		local p = wallAt(we)
		speciesBurst(cast, "InkBurst", { at = p, size = 50, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		burst(cast, "Impact", "ShockRingGround", { at = p, size = width, color = { emissive = ART.deep, dark = ART.dark } })
	end)
end

-- ── F Undertint: it sinks into its shadow, crosses as a stain and erupts under the pack with all eight arms ────────
M.F = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local mv = type(k.movement) == "table" and k.movement or {}
	local land = (cast.fp and cast.fp.origin) or (typeof(mv.to) == "Vector3" and mv.to) or (cast.casterFloor + dir * 28)
	land = Vector3.new(land.X, cast.floorY, land.Z)
	local from = typeof(mv.from) == "Vector3" and Vector3.new(mv.from.X, cast.floorY, mv.from.Z) or cast.casterFloor
	local ms, mf = mv.start or (R - 0.4), mv.finish or C
	local radius = (cast.fp and cast.fp.radius) or 22
	local reduced = qualityOf(cast) == "Reduced"
	-- the pet is in its own shadow (under the floor) from the dive to the tail: hidden on this client (rw01: its arms
	-- stayed above the floor in the camera foreground while only the Body bone sank)
	cast.hideFrom, cast.hideTo = R - 0.2, E - 0.3
	-- a manual cast's follower is the same Inkwake: it dives too (performPets hides only a pet caster's model)
	if cast.casterKind ~= "pet" then
		local hidden
		element(cast, function(t)
			local model = companion(cast.userId, cast.speciesId)
			local want = model ~= nil and t >= cast.hideFrom and t < cast.hideTo
			if want then
				diveHide[model] = true
				hidden = model
			elseif hidden then
				diveHide[hidden] = nil -- PetController's own modifier write restores it next frame
				hidden = nil
			end
			return t < E or hidden ~= nil
		end)
	end
	-- The stain: a glossy black ellipse with a cyan rim, gathering under the caster, racing across the floor, opening
	-- at the landing.
	local stain = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.ink)
	local stainRim = ownPart(cast, "cyl", Enum.Material.Neon, ART.deep)
	local wake = {}
	for i = 1, (if reduced then 2 else 5) do
		wake[i] = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.ink)
	end
	if stain then
		stain.Reflectance = 0.05
	end
	local function stainAt(t)
		return from:Lerp(land, smooth(lin(t, ms, mf)))
	end
	element(cast, function(t)
		local grow = smooth(lin(t, W, ms))
		local open = smooth(lin(t, mf - 0.05, C + 0.15))
		local fade = 1 - lin(t, C + 0.2, E - 0.1)
		if grow <= 0.02 or fade <= 0 then
			for _, p in { stain, stainRim, table.unpack(wake) } do
				if p then
					p.CFrame = PARK
				end
			end
			return t < E
		end
		local p = stainAt(t)
		local d = 6 * grow + 12 * open
		local flat = CFrame.new(p + UP * 0.12) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z), 0) * CFrame.Angles(0, 0, rad(90))
		if stain then
			stain.Size = Vector3.new(0.12, d * 0.75, d)
			stain.CFrame = flat
			stain.Transparency = 1 - fade
		end
		if stainRim then
			stainRim.Size = Vector3.new(0.06, d * 0.75 + 0.6, d + 0.6)
			stainRim.CFrame = flat * CFrame.new(-0.05, 0, 0)
			stainRim.Transparency = 1 - fade
		end
		local moving = t > ms and t < mf + 0.1
		for i, w in wake do
			if w then
				if not moving then
					w.CFrame = PARK
				else
					local q = stainAt(t - i * 0.05)
					local wd = d * (0.7 - i * 0.1)
					w.Size = Vector3.new(0.1, wd * 0.6, wd)
					w.CFrame = CFrame.new(q + UP * 0.1) * CFrame.Angles(0, math.atan2(-dir.X, -dir.Z), 0) * CFrame.Angles(0, 0, rad(90))
					w.Transparency = 0.2 + 0.12 * i
				end
			end
		end
		return t < E
	end)
	-- The eruption: eight tentacles burst up out of the stain under the pack, spread out from it and curl outward and
	-- down, each tip twisted a little off its spoke so the curls read in profile and the eight never stand as a flat
	-- star of blades (return r1). Thick at the base, tapering, suckers on the inner side of each curl.
	local arms = if reduced then 5 else 8
	for i = 1, arms do
		local a = rad(22.5 + (i - 1) * 360 / arms)
		local out = dir * math.cos(a) + right(dir) * math.sin(a)
		local twist = if i % 2 == 0 then 38 else -38
		local tn = shapeTentacle(newTentacle(cast, if reduced then 4 else 7, 21 - (i % 3) * 1.5, 3.4, if reduced then 2 else 4, nil, if reduced then 0 else 1), 1.2, -0.3)
		local p = land + out * 3.5
		local facing = turnFlat(out, twist)
		tentacleRise(cast, tn, function(t)
			local spread = rad(14 + 16 * smooth(lin(t, C, C + 0.35)))
			return standFrame(p, facing, out, spread)
		end, C - 0.02 + (i % 2) * 0.03, 0.14, C + 0.3, -0.6, 2.8 + (i % 3) * 0.25, 0.7, E - 0.4, E - 0.05, 0)
	end
	at(cast, C, function()
		inkFlash(cast, land + UP * 3, 12)
		speciesBurst(cast, "InkBurst", { at = land, size = 56, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		-- kept well inside the camera (Studio r01: radius x1.4 drew a bright ring round the camera)
		burst(cast, "Impact", "ShockRingGround", { at = land, size = radius * 0.5, color = { emissive = ART.deep, dark = ART.dark } })
	end)
	at(cast, ms, function()
		speciesBurst(cast, "InkSplat", { at = from, size = 24, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SkidDust" })
	end)
end

-- ── R Negative tide: every pool drains toward the caster and an ink braid winds up in front of it ────────────────
M.R = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local fp = cast.fp or {}
	local reduced = qualityOf(cast) == "Reduced"
	-- a whirlpool just ahead of the caster's pull point (return r1: no totem on the caster; ruling 18:40: the streams
	-- rise as an open spiral funnel reaching 16+ at its rim). 6 ahead so the widening funnel never closes round the avatar.
	local whirl = cast.casterFloor + dir * 11
	local fanR = fp.radius or 32
	local half = rad((fp.angle or 140) * 0.5)
	-- Streams: ink flowing along the floor from the fan rim and from every drained pool, spiralling into the whirlpool.
	local sources = {}
	local ns = if reduced then 4 else 7
	for i = 1, ns do
		local a = -half + (i - 0.5) / ns * half * 2
		table.insert(sources, cast.casterFloor + turnFlat(dir, math.deg(a)) * (fanR * 0.92))
	end
	-- The funnel (hero, created first so the part cap never starves it): open helical strands of glossy ink, each a
	-- chain of overlapping slabs climbing from the whirl's mouth and widening to a lit cyan rim 18 up, see-through
	-- between the strands, spinning with the flow; a cyan skin ring rides up each strand.
	local FH, FR0, FR1 = 18, 1.4, 7.5
	local NS, NJ = if reduced then 3 else 7, if reduced then 5 else 7 -- P2: 7 kit legs a strand at Full (pool budget)
	local strands = {}
	for s_ = 1, NS do
		local segs = {}
		for j = 1, NJ do
			local top = j == NJ
			local p = kitSeg(cast, "Z", "block", if top then Enum.Material.Neon else Enum.Material.SmoothPlastic, if top then ART.deep else ART.ink, 30)
			if p then
				p.Reflectance = 0
			end
			segs[j] = p
		end
		-- retrofit G03: the cyan skin ring is a flattened Neon SphereShell lens (Z along the flow); the disc is the fallback
		local lens = acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = if s_ % 2 == 0 then ART.lime else ART.saturated,
			transparency = 1, outline = false, size = Vector3.one })
		local ring = if lens then nil else ownPart(cast, "cyl", Enum.Material.Neon, if s_ % 2 == 0 then ART.lime else ART.saturated, 30)
		table.insert(strands, { segs = segs, ring = ring, lens = lens, ph = (s_ - 1) / NS * math.pi * 2 })
	end
	local function funnelAt(v, ph, t, grow)
		local a = ph + v * math.pi * 1.5 + t * 3.2
		local r = FR0 + (FR1 - FR0) * v ^ 1.7
		return whirl + Vector3.new(math.cos(a) * r, FH * v * grow + 0.3, math.sin(a) * r)
	end
	element(cast, function(t)
		local grow = smooth(lin(t, W + (R - W) * 0.3, R + 0.05))
		local fade = 1 - lin(t, C + 0.35, E - 0.05)
		local show = grow * fade
		for _, st in strands do
			if show <= 0.03 then
				for _, p in st.segs do
					p.CFrame = PARK
				end
				if st.ring then
					st.ring.CFrame = PARK
				end
				if st.lens then
					st.lens:SetTransparency(1)
					st.lens:PivotTo(PARK)
				end
				continue
			end
			for j, p in st.segs do
				if p then
					local v0, v1 = (j - 1) / NJ, j / NJ
					local a_, b_ = funnelAt(v0, st.ph, t, grow), funnelAt(v1, st.ph, t, grow)
					local w = (1.1 - 0.4 * v0) * (0.5 + 0.5 * grow)
					local len = (b_ - a_).Magnitude
					local mid = (a_ + b_) * 0.5
					-- a ribbon of water: wide across the flow, thin toward the axis (its up vector points out of the funnel)
					local radial = unitFlat(mid - whirl, dir)
					local top = j == NJ
					p.Size = if top then Vector3.new(w * 0.7, 0.3, len * 0.9) else Vector3.new(w * 1.4, w * 0.35, len * 1.15 + 0.2)
					p.CFrame = CFrame.lookAt(mid, b_, radial)
					-- the far side of the funnel reads through the gaps, dimmer (depth; rw03: the crossing strands read as a basket)
					local far = math.clamp(radial:Dot(unitFlat(whirl - cameraPos(), dir)) * 1.5, 0, 1)
					p.Transparency = 1 - fade * (1 - 0.6 * far)
				end
			end
			if st.ring then
				local v = ((t * 0.9) + st.ph / (math.pi * 2)) % 1
				local a_, b_ = funnelAt(v, st.ph, t, grow), funnelAt(math.min(1, v + 0.04), st.ph, t, grow)
				local d = (1.4 + 1.4 * v) * show
				st.ring.Size = Vector3.new(0.15, d, d)
				st.ring.CFrame = CFrame.lookAt(a_, b_ + (b_ - a_) * 0.01 + Vector3.new(0, 1e-3, 0)) * CFrame.Angles(0, rad(90), 0)
				st.ring.Transparency = 1 - fade
			elseif st.lens then
				local v = ((t * 0.9) + st.ph / (math.pi * 2)) % 1
				local a_, b_ = funnelAt(v, st.ph, t, grow), funnelAt(math.min(1, v + 0.04), st.ph, t, grow)
				local d = (1.4 + 1.4 * v) * show
				st.lens:SetSize(Vector3.new(d * 1.05, d * 1.05, 0.3))
				st.lens:PivotTo(CFrame.lookAt(a_, b_ + (b_ - a_) * 0.01 + Vector3.new(0, 1e-3, 0)))
				st.lens:SetTransparency(1 - fade)
			end
		end
		return t < E
	end)
	local ink = type(k.hook) == "table" and type(k.hook.ink) == "table" and k.hook.ink or nil
	for _, pool in (ink and ink.pools) or {} do
		if typeof(pool.position) == "Vector3" and #sources < (if reduced then 6 else 10) then
			table.insert(sources, Vector3.new(pool.position.X, cast.floorY, pool.position.Z))
		end
	end
	local per = if reduced then 2 else 3
	local streams = {}
	local field = softField(cast)
	for si, src in sources do
		for j = 1, per do
			-- retrofit G03: each blob is a glossy SphereShell core in its tone; the first of each stream is a full
			-- Soft.Glob (ink trail + cyan shine, which takes the glint disc's job). The plain balls are the fallback.
			local core = field and acquire(cast, "SphereShell", { material = Enum.Material.SmoothPlastic, color = if j % 2 == 1 then ART.cloud else ART.sheen,
				transparency = 1, outline = false, size = Vector3.one })
			if core then
				local shine = (j == 1) and acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = if si % 2 == 0 then ART.lime else ART.saturated,
					transparency = 1, outline = false, size = Vector3.one }) or nil
				local glob = (j == 1) and Soft.Glob(field, { colour = ART.ink, size = 2.6, core = core, shine = shine,
					glint = if si % 2 == 0 then ART.lime else ART.saturated }) or nil
				table.insert(streams, { core = core, glob = glob, src = src, j = j, si = si })
				continue
			end
			local p = ownPart(cast, "ball", Enum.Material.SmoothPlastic, if j % 2 == 1 then ART.ink else ART.sheen)
			-- a cyan skin ring riding the flow every other blob
			local glint = (j == 1) and ownPart(cast, "cyl", Enum.Material.Neon, if si % 2 == 0 then ART.lime else ART.saturated) or nil
			if p then
				p.Reflectance = 0.1
				table.insert(streams, { part = p, glint = glint, src = src, j = j, si = si })
			end
		end
	end
	local spin = 1 -- the whirl turns the streams' approach into a spiral
	element(cast, function(t)
		local flow = lin(t, W + (R - W) * 0.25, C + 0.3)
		local fade = 1 - lin(t, C + 0.35, C + 0.7)
		for _, s in streams do
			local u = math.clamp(flow * 1.2 - (s.j - 1) * 0.06 - (s.si % 3) * 0.03, 0, 1)
			if s.core and (flow <= 0 or fade <= 0 or u >= 1) then
				if s.glob then
					Soft.GlobHide(s.glob)
				else
					s.core:SetTransparency(1)
					s.core:PivotTo(PARK)
				end
			elseif s.core then
				local e = u * u
				local rel = s.src - whirl
				local ang = spin * e * e * 2.2
				local relR = Vector3.new(rel.X * math.cos(ang) - rel.Z * math.sin(ang), 0, rel.X * math.sin(ang) + rel.Z * math.cos(ang))
				local p = whirl + relR * (1 - e)
				local sz = (2.6 - 0.25 * s.j + 0.9 * (1 - e)) * 0.75
				local at_ = p + UP * (sz / 0.75 * 0.2)
				if s.glob then
					-- GlobPlace sizes the core at 0.86 of the blob: pass the ball's diameter / 0.86
					Soft.GlobPlace(s.glob, at_, sz / 0.86, fade)
				else
					s.core:SetSize(Vector3.one * sz)
					s.core:PivotTo(CFrame.new(at_))
					s.core:SetTransparency(1 - fade)
				end
			elseif flow <= 0 or fade <= 0 or u >= 1 then
				s.part.CFrame = PARK
				if s.glint then
					s.glint.CFrame = PARK
				end
			else
				local e = u * u
				local rel = s.src - whirl
				local ang = spin * e * e * 2.2 -- the last stretch swings round the whirl
				local relR = Vector3.new(rel.X * math.cos(ang) - rel.Z * math.sin(ang), 0, rel.X * math.sin(ang) + rel.Z * math.cos(ang))
				local p = whirl + relR * (1 - e)
				local sz = 2.6 - 0.25 * s.j + 0.9 * (1 - e)
				local fwd = unitFlat(whirl - p, dir)
				s.part.Size = Vector3.one * sz * 0.75 -- a Ball stays round
				s.part.CFrame = CFrame.new(p + UP * (sz * 0.2) + fwd * 0)
				s.part.Transparency = 1 - fade
				if s.glint then
					local d = sz * 0.55
					s.glint.Size = Vector3.new(0.12, d, d)
					s.glint.CFrame = CFrame.new(p + UP * (sz * 0.4)) * CFrame.Angles(0, 0, rad(90))
					s.glint.Transparency = 1 - fade
				end
			end
		end
		return t < E
	end)
	-- The haul: four tentacles lying flat on the floor, reaching out from the whirlpool across the fan and coiling back
	-- in as the pools drain (the drag), their curls in the floor plane (read from the follow camera above), suckers on
	-- the inner side. They spin slowly with the whirl; none reaches back toward the camera.
	local nArms = 3
	for i = 1, nArms do
		local a0 = -55 + (i - 1) * 110 / math.max(1, nArms - 1)
		local tn = shapeTentacle(newTentacle(cast, if reduced then 4 else 6, 17, 2.6, 2, 30, 0), 1.3, 0)
		element(cast, function(t)
			local reach = smooth(lin(t, W + (R - W) * 0.2, R))
			local haul = smooth(lin(t, R, C + 0.15))
			local gone = smooth(lin(t, C + 0.25, C + 0.6))
			local s = reach * (1 - 0.45 * haul) * (1 - gone)
			if s <= 0.02 then
				hideTentacle(tn)
				return t < E
			end
			local out = turnFlat(dir, a0 - 40 * haul)
			local lat = UP:Cross(out) -- lookAt this: its RightVector is `out`
			local foot = whirl + out * 1.5 + UP * 0.9
			local base = CFrame.lookAt(foot, foot + lat) * CFrame.Angles(0, 0, rad(-90)) -- +Y along the floor, out
			drawTentacle(tn, base, 1.2 + 3.4 * haul, 0.5, s, 1, t)
			return t < E
		end)
	end
	-- The whirlpool: a low glossy ink rim spinning on the floor, with a dark swirl inside.
	local floorSwirl = mesh(cast, "RingWall", ART.ink, Enum.Material.SmoothPlastic, Vector3.new(12, 1.2, 12))
	local pit = ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.black)
	element(cast, function(t)
		local sw = smooth(lin(t, W + (R - W) * 0.3, R)) * (1 - lin(t, C + 0.4, E))
		if sw <= 0.02 then
			hide(floorSwirl)
			if pit then
				pit.CFrame = PARK
			end
		else
			if floorSwirl then
				floorSwirl:SetSize(Vector3.new(15 * sw, 1.0, 15 * sw))
				floorSwirl:PivotTo(CFrame.new(whirl) * CFrame.Angles(0, -t * 6, 0))
			end
			if pit then
				pit.Size = Vector3.new(0.12, 13 * sw, 13 * sw)
				pit.CFrame = CFrame.new(whirl + UP * 0.1) * CFrame.Angles(0, 0, rad(90))
			end
		end
		return t < E
	end)
	at(cast, W + (R - W) * 0.3, function()
		speciesBurst(cast, "InkSwirl", { at = whirl, size = 34, loopFor = math.max(0.3, C - clockOf(cast)), color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
	at(cast, C, function()
		inkFlash(cast, whirl + UP * 1.5, 7)
		speciesBurst(cast, "InkSplat", { at = whirl, size = 36, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
		burst(cast, "Impact", "ShockRingGround", { at = whirl, size = 10, color = { emissive = ART.deep, dark = ART.dark } })
	end)
end

-- ── Q Midnight mantle: the black sea, the dark sky, eight 50-tall tentacles, the slams and the eye ───────────────
M.Q = function(cast)
	local k = cast.k
	local W, R, C, E = k.windupAt, k.releaseAt, k.contactAt, k.tailUntil
	local dir = cast.dir
	local parts = partTimes(cast)
	local sea = parts[1] or { at = C, footprint = cast.fp }
	local eyeP = parts[#parts] or { at = C + 2.0 }
	local centre = (sea.footprint and sea.footprint.origin) or (cast.casterFloor + dir * 50)
	centre = Vector3.new(centre.X, cast.floorY, centre.Z)
	local seaR = (sea.footprint and sea.footprint.radius) or 36
	local reduced = qualityOf(cast) == "Reduced"
	local rgt = right(dir)
	-- own-part cap (return r2: <= 120 at Full): 8 arms x (6 segs + 6 suckers + 1 core) + 8 ring dashes + eye 4 ~ 116
	-- (r2h: 4 suckers left the mid value at 0.045, needs 0.05);
	-- Reduced 8 x (5 + 2) + 6 + 4 ~ 66 (cap 70). The sea is soft (a volume + kit meshes), no own parts.
	local extra = if reduced then 10 else 30
	local eyeAt = eyeP.at or (C + 2.0)

	-- Sky: the arbiter darkens this client's sky to a violet midnight while the sea stands, and lets it back at the end.
	local piece
	pcall(function()
		piece = SkySetPiece.Push(KIT_ID)
	end)
	cast.sky = piece
	element(cast, function(t)
		if not piece then
			return false
		end
		-- the night holds through the eye (Studio r10: it lifted as the eye opened)
		local night = smooth(lin(t, W + 0.1, R)) * (1 - smooth(lin(t, math.max(eyeAt + 0.9, E - 0.8), E - 0.1)))
		local baseB = piece:Base("Lighting", "Brightness") or 2
		local baseClock = piece:Base("Lighting", "ClockTime") or 14
		piece:Set({
			-- a sky gone dark: the clock runs to a violet night (Studio r11: Brightness alone left a daylight sky)
			Lighting = { Brightness = baseB * (1 - 0.6 * night), ClockTime = baseClock + (20.6 - baseClock) * night,
				OutdoorAmbient = (piece:Base("Lighting", "OutdoorAmbient") or Color3.fromRGB(128, 128, 128)):Lerp(Color3.fromRGB(70, 60, 110), night) },
			ColorCorrection = { Brightness = -0.04 * night, Contrast = 0.16 * night, Saturation = -0.25 * night,
				-- a light violet tint: a deep tint greyed every white core under it (Studio r07: the Q's bright share stuck at 0.0095)
				TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(232, 226, 250), night) },
		})
		if t >= E then
			piece:Pop()
			return false
		end
		return true
	end)

	-- The sea is SOFT (owner rule 3 Dec; return r2 21:00): ink wells up through the floor as an AbyssSea volume (dark
	-- swell + bioluminescent motes, two sheets) born at random points over the whole D-XL disc, with mounds bubbling up
	-- in the anticipation (denser births at three points), over a dark core: a low glossy DomeSmooth swell (60% of the
	-- width) and a DiscRipple ink surface, edged by a RingTorus rim (kit meshes; the flat cylinder disc, cylinder rim and
	-- ball mounds are gone: plain primitives). It drains into the eye at the end.
	local swell = mesh(cast, "DomeSmooth", ART.ink, Enum.Material.SmoothPlastic, Vector3.new(4, 1, 4))
	local ripple = mesh(cast, "DiscRipple", ART.ink, Enum.Material.SmoothPlastic, Vector3.new(4, 0.4, 4))
	-- the sea floor: a flat glossy ink dome over the whole disc (kit mesh) so the Director's Neon ShockDisc under the D-XL
	-- can't show through the ripple as a bright cyan floor (r2a: a pale cyan disc under the arms; J8)
	local surface = mesh(cast, "DomeSmooth", ART.ink, Enum.Material.SmoothPlastic, Vector3.new(4, 0.3, 4))
	-- the rim is a dark teal glossy torus (r2b: a Neon torus scaled to the D-XL drew a thick bright cyan floor band; J8)
	local rimLine = mesh(cast, "RingTorus", ART.saturated, Enum.Material.SmoothPlastic, Vector3.new(4, 0.5, 4))
	local rng = rngFor(cast, 2828)
	local mounds = {}
	for _ = 1, (if reduced then 2 else 3) do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(6, seaR * 0.7)
		table.insert(mounds, { pos = centre + Vector3.new(math.cos(a), 0, math.sin(a)) * r, at = W + rng:NextNumber(0, 0.6) })
	end
	local function seaRadius(t)
		local well = smooth(lin(t, W + 0.3, C + 0.1))
		local drain = smooth(lin(t, eyeAt + 0.15, E - 0.15))
		return seaR * well * (1 - drain)
	end
	local seaVol, owed, lastT = nil, 0, nil
	local SEA_RATE = if reduced then 40 else 46 -- r2f: denser, bigger puffs ballooned into black blobs -- births per second over the disc (Reduced halves inside the player)
	element(cast, function(t)
		local r = seaRadius(t)
		local dt = if lastT then math.clamp(t - lastT, 0, 0.1) else 0
		lastT = t
		if r <= 0.3 then
			hide(swell)
			hide(surface)
			hide(ripple)
			hide(rimLine)
		else
			if swell then
				swell:SetSize(Vector3.new(r * 1.2, 1.9, r * 1.2))
				swell:PivotTo(CFrame.new(centre + UP * 0.05) * CFrame.Angles(0, t * 0.3, 0))
			end
			if surface then
				-- r2full: the dome's thin edge sat under the Director ShockDisc (a bright cyan annulus showed): lift it and
				-- widen it past the D-XL edge so its base sits over the disc
				surface:SetSize(Vector3.new(r * 2.2 + 3, 0.6, r * 2.2 + 3))
				surface:PivotTo(CFrame.new(centre + UP * 0.45))
			end
			if ripple then
				ripple:SetSize(Vector3.new(r * 1.9, 0.35, r * 1.9))
				ripple:PivotTo(CFrame.new(centre + UP * 0.12) * CFrame.Angles(0, -t * 0.5, 0))
			end
			if rimLine then
				rimLine:SetSize(Vector3.new(r * 2 + 2.4, 0.5, r * 2 + 2.4))
				rimLine:PivotTo(CFrame.new(centre + UP * 0.15))
			end
		end
		if not seaVol and t >= W + 0.3 and t < eyeAt then
			seaVol = inkVolume(cast, "AbyssSea", {
				at = PARK, box = Vector3.one, size = if reduced then 30 else 22, rate = 0, lifetime = 1.6,
				reserve = if reduced then 40 else 80, color = { dark = INK_TINT, emissive = ART.lime }, passes = { "dark", "emissive" },
				spin = 14, rise = 1.2, brightness = 2.4, hero = false,
			})
		end
		if seaVol and seaVol.holder then
			local live = r > 1 and t < eyeAt + 0.4
			local f = partFactor(seaVol.holder, cast.floorY)
			if live and f > 0.45 then
				owed += SEA_RATE * (if reduced then 0.5 else 1) * dt * (r / seaR)
				-- mounds: denser births at three points while they bubble up in the anticipation
				for _, m in mounds do
					if t >= m.at and t < m.at + 0.7 then
						Flip.VolumePuff(seaVol, m.pos + UP * 1.2, 2.5, 1)
					end
				end
				while owed >= 1 do
					owed -= 1
					local a, d = rng:NextNumber(0, math.pi * 2), math.sqrt(rng:NextNumber()) * r * 0.92
					Flip.VolumePuff(seaVol, centre + Vector3.new(math.cos(a) * d, 1.2, math.sin(a) * d), 1.5, 1)
				end
			end
			-- leave the holder on the sea's bounds (the gate reads the box)
			Flip.VolumeSet(seaVol, CFrame.new(centre + UP * 1.6), Vector3.new(r * 2, 3.2, r * 2))
		end
		return t < E
	end)
	at(cast, eyeAt + 0.4, function()
		if seaVol then
			Flip.VolumeEnd(seaVol)
		end
	end)

	-- Cyan rings pulsing outward across the sea (own Neon dashes: pooled rings stop drawing past ~30 studs).
	local nr, dashes = 1, if reduced then 6 else 8 -- one ring (return r2 part budget; rw03 had two for the mid share)
	local rings = {}
	for i = 1, nr do
		local list = {}
		for j = 1, dashes do
			local p = ownPart(cast, "block", Enum.Material.Neon, if i == 1 then ART.saturated else ART.lime, extra)
			if p then
				table.insert(list, { part = p, a = (j - 0.5) / dashes * math.pi * 2 })
			end
		end
		table.insert(rings, { list = list, off = (i - 1) / nr })
	end
	element(cast, function(t)
		local live = smooth(lin(t, R - 0.1, R + 0.1)) * (1 - smooth(lin(t, eyeAt, eyeAt + 0.3)))
		for _, ring in rings do
			local u = ((t - R) / 0.9 + ring.off) % 1
			local rr = 4 + (seaR - 5) * u
			local show = live * (1 - u) * (if t < R - 0.1 then 0 else 1)
			for _, d in ring.list do
				if show <= 0.03 then
					d.part.CFrame = PARK
				else
					local p = centre + Vector3.new(math.cos(d.a), 0, math.sin(d.a)) * rr + UP * 0.35
					local len = 2 * rr * math.sin(math.pi / dashes) * 0.8
					d.part.Size = Vector3.new(len, 0.3, 3.6)
					d.part.CFrame = CFrame.lookAt(p, p + Vector3.new(-math.sin(d.a), 0, math.cos(d.a)))
						* CFrame.Angles(0, rad(90), 0)
					d.part.Transparency = 1 - show
				end
			end
		end
		return t < E
	end)

	-- The eight tentacles (hero, 50 tall) stand on the far three quarters of the rim, the near quarter open, so the
	-- follow camera sees the whole ring from outside (return r1: at 22.5 + 45k the near pair stood either side of the
	-- camera). Each is thick at the base and tapering, leaning in over the sea, its curl turned across the camera's view
	-- (a hook in profile, tips curling toward the middle of the frame) with two rows of suckers on the inner side of the
	-- curl. They rise at the release, stand for a beat (the identity frame), then fall one after another along their slam
	-- lanes toward the centre (each lane's part time), lie on the sea and sink as it drains. Angles match the kit's
	-- Q_SLAM_ORDER.
	local slams = {}
	for i = 2, #parts - 1 do
		table.insert(slams, parts[i])
	end
	local ORDER = { 16.875, -16.875, 50.625, -50.625, 84.375, -84.375, 118.125, -118.125 }
	local RIM = 32
	-- Return r2: the follow camera (22 behind, 13 up, ~21 deg down) sees only ~27 (near pair) to ~39 (far pair) studs up
	-- at the rim, so each arm is sized to its distance: the far pair longest (apex ~45, the slot height), the near pair
	-- shortest (apex ~29), all inside the frame. Shape (all arms): an S root bending outward (-0.45 rad), then a
	-- progressive curl of 3.4 rad toward the sea (pow 1.6), so the arm visibly bends from ~8-15 up and its tip hooks over
	-- and down inward (~0.21 L in from the foot). Thick base tapering fast (taper 0.7). 7 longer segments, 4 suckers, one
	-- white-hot core on the lowest sucker at Full (r2d: with the sea black the Q lost its white: three values BLOCKED). Lengths by pair: 72 / 64 / 56 / 46 (apex 0.62 L).
	local LEN = { 72, 72, 62, 62, 50, 50, 38, 38 } -- r2b: the near pairs still left the frame top
	for i, a in ORDER do
		local slam = slams[i] or { at = C + 0.85 + (i - 1) * 0.12 }
		local ar = rad(a)
		local out = dir * math.cos(ar) + rgt * math.sin(ar)
		local foot = centre + out * RIM
		local inward = -out
		-- curl across the view, toward the middle of the frame, with a share of inward so the tips hang over the sea
		local facing = unitFlat(acrossView(foot, centre - foot) * 0.8 + inward * 0.45, inward)
		local L = LEN[i]
		local tn = shapeTentacle(newTentacle(cast, if reduced then 4 else 6, L, 6.6 * L / 72 + 1.4, if reduced then 2 else 6, extra, if reduced then 0 else 1), 1.6, -0.3)
		tn.taper = 0.7
		-- the curled tips catch a violet sheen (the night sky's glint on wet ink): the Q's mid value with the suckers (r2i 0.049)
		for si = math.max(1, tn.n - 1), tn.n do
			if tn.segs[si] then
				tn.segs[si].Color = Color3.fromRGB(96, 76, 160)
			end
		end
		tn.coreScale = 0.78 -- a bigger white-hot centre in the lowest sucker (r2g: bright 0.009, needs 0.01)
		tn.suckerScale = 0.8 -- r2e/f: the slimmer arms shrank the cyan suckers and the Q lost its mid value
		local lyingS = 30 / L -- the slammed arm lies ~30 along its lane (rim to centre)
		local riseAt = R - 0.05 + (i - 1) * 0.04
		element(cast, function(t)
			if t < riseAt or t > E then
				hideTentacle(tn)
				return t < E
			end
			local grow = outBack(lin(t, riseAt, riseAt + 0.35))
			local fall = smooth(lin(t, slam.at - 0.16, slam.at)) -- lands on its lane at the part time
			local sinkU = smooth(lin(t, eyeAt + 0.1, E - 0.2))
			local sway = math.sin(t * 2.2 + i) * 0.05 * (1 - fall)
			-- standing: the root leans 0.15 out (with the S root bend); on the slam it pitches 88 deg in along its lane
			local leanV = facing * (-(0.15 + sway) * (1 - fall)) + inward * (rad(88) * fall)
			local base = standFrame(foot, facing, leanV, leanV.Magnitude) * CFrame.new(0, -6 * sinkU, 0)
			-- standing: the hooked curl breathing; on the slam the arm shortens and nearly straightens on its lane
			local curl = (3.4 + 0.25 * math.sin(t * 3 + i)) * (1 - fall) + 0.5 * fall
			drawTentacle(tn, base, curl, 0.6 * (1 - fall), grow * (1 - (1 - lyingS) * fall) * (1 - 0.3 * sinkU), 1 - smooth(lin(t, E - 0.35, E)), t)
			return t < E
		end)
		at(cast, riseAt, function()
			speciesBurst(cast, "InkBurst", { at = foot, size = 50, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "DustColumn" })
		end)
		at(cast, slam.at, function()
			-- the slam: a dark ink splash along the lane and cyan glints; no white flash (the held frame stays on the
			-- standing ring, Decisions)
			local mid = foot:Lerp(centre, 0.55)
			speciesBurst(cast, "InkSplat", { at = mid, size = 40, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
			if not reduced and i % 2 == 0 then
				burst(cast, "Impact", "DustSkirt", { at = mid, size = 14, color = { dark = ART.dark, emissive = ART.deep } })
			end
		end)
	end

	-- The eye (phase 2): a wine-plum eye opens in the ink at the centre, tilted up toward the camera, with a
	-- horizontal black pupil and a hot plum iris rim; ink lids part over it; the sea drains into it.
	-- retrofit G03: the eye is kit meshes (mesh-requests: RimDisc). Sclera a plum RimDisc with its outline, the iris a
	-- Neon RimDisc rim behind it, the pupil a black RimDisc squashed to a slit, the glint a Neon SphereShell. The old
	-- cylinders, block and ball are the fallback when the pool refuses.
	local eyeSclera = acquire(cast, "RimDisc", { material = Enum.Material.SmoothPlastic, color = ART.plum, transparency = 1, size = Vector3.one })
	local eyeIris = eyeSclera and acquire(cast, "RimDisc", { material = Enum.Material.SmoothPlastic, color = ART.plumHot, transparency = 1, outline = false,
		size = Vector3.one }) or nil
	local eyePupil = eyeIris and acquire(cast, "RimDisc", { material = Enum.Material.SmoothPlastic, color = ART.black, transparency = 1, outline = false,
		size = Vector3.one }) or nil
	local eyeGlint = eyePupil and not reduced and acquire(cast, "SphereShell", { material = Enum.Material.Neon, color = ART.core, transparency = 1,
		outline = false, size = Vector3.one }) or nil
	if eyeIris then
		eyeIris.Part.Material = Enum.Material.Neon
	end
	local kitEye = eyePupil ~= nil
	local sclera = not kitEye and ownPart(cast, "cyl", Enum.Material.SmoothPlastic, ART.plum, extra) or nil
	local iris = not kitEye and ownPart(cast, "cyl", Enum.Material.Neon, ART.plumHot, extra) or nil
	local pupil = not kitEye and ownPart(cast, "block", Enum.Material.SmoothPlastic, ART.black, extra) or nil
	local glintE = not kitEye and not reduced and ownPart(cast, "ball", Enum.Material.Neon, ART.core, extra) or nil
	-- the eye opens by its own height (an elliptical disc squashed to a slit, then round); ink lid blocks read as
	-- floating black slabs (Studio r11) and are gone
	local lidA, lidB = nil, nil
	local toCam = unitFlat(cameraPos() - centre, -dir)
	element(cast, function(t)
		local open = outBack(lin(t, eyeAt - 0.1, eyeAt + 0.3))
		local close = smooth(lin(t, E - 0.5, E - 0.1))
		local s = open * (1 - close)
		if s <= 0.02 then
			for _, p in { sclera, iris, pupil, glintE, lidA, lidB } do
				if p then
					p.CFrame = PARK
				end
			end
			for _, h in { eyeSclera, eyeIris, eyePupil, eyeGlint } do
				if h then
					h:SetTransparency(1)
					h:PivotTo(PARK)
				end
			end
			return t < E
		end
		local D = 30
		-- the eye plane faces the camera, tilted 35 deg up from the sea (its normal is local +X of the cylinder); its
		-- lower rim rests on the sea (Studio r10: centred 4 up, its lower half sank under the floor and it read as a dome)
		local hc = 0.6 + D * 0.5 * math.sin(rad(35)) * s
		local face = CFrame.lookAt(centre + UP * hc, centre + UP * hc + (toCam * math.cos(rad(55)) + UP * math.sin(rad(55))))
		local disc = face * CFrame.Angles(0, rad(90), 0) -- cylinder axis (X) along the face normal
		local openV = 0.12 + 0.88 * smooth(lin(t, eyeAt, eyeAt + 0.45))
		if kitEye then
			-- RimDisc: Y is its thickness axis. Turn it so Y is the face normal (toward the camera), X across, Z up the face.
			local dcf = face * CFrame.Angles(rad(-90), 0, 0)
			eyeIris:SetSize(Vector3.new(D * s + 1.4, 0.5, (D * s + 1.4) * openV))
			eyeIris:PivotTo(dcf * CFrame.new(0, -0.15, 0))
			eyeIris:SetTransparency(0)
			eyeSclera:SetSize(Vector3.new(D * s, 0.6, D * s * openV))
			eyeSclera:PivotTo(dcf)
			eyeSclera:SetTransparency(0)
			local pw = D * 0.55 * s
			local ph = math.min(D * 0.12 * s * (1 + 0.5 * smooth(lin(t, eyeAt + 0.3, eyeAt + 0.8))), D * s * openV * 0.8)
			eyePupil:SetSize(Vector3.new(pw, 0.4, ph))
			eyePupil:PivotTo(dcf * CFrame.new(0, 0.4, 0))
			eyePupil:SetTransparency(0)
			if eyeGlint then
				eyeGlint:SetSize(Vector3.one * 1.8 * s)
				eyeGlint:PivotTo(face * CFrame.new(D * 0.18 * s, D * 0.16 * s * openV, -0.6))
				eyeGlint:SetTransparency(0)
			end
		end
		if iris then
			iris.Size = Vector3.new(0.2, (D * s + 1.4) * openV, D * s + 1.4)
			iris.CFrame = disc * CFrame.new(-0.1, 0, 0)
			iris.Transparency = 0
		end
		if sclera then
			sclera.Size = Vector3.new(0.3, D * s * openV, D * s)
			sclera.CFrame = disc
			sclera.Transparency = 0
		end
		if pupil then
			pupil.Size = Vector3.new(D * 0.55 * s, math.min(D * 0.12 * s * (1 + 0.5 * smooth(lin(t, eyeAt + 0.3, eyeAt + 0.8))), D * s * openV * 0.8), 0.4)
			pupil.CFrame = face * CFrame.new(0, 0, -0.3)
			pupil.Transparency = 0
		end
		if glintE then
			glintE.Size = Vector3.one * 1.8 * s
			glintE.CFrame = face * CFrame.new(D * 0.18 * s, D * 0.16 * s * openV, -0.6)
			glintE.Transparency = 0
		end
		local part = smooth(lin(t, eyeAt, eyeAt + 0.45)) * (1 - close)
		for j, lid in { lidA, lidB } do
			if lid then
				local sgn = if j == 1 then 1 else -1
				lid.Size = Vector3.new(D * 1.3, D * 0.55, 0.5)
				lid.CFrame = face * CFrame.new(0, sgn * (D * 0.27 + D * 0.42 * part), -0.5)
				lid.Transparency = 0
			end
		end
		return t < E
	end)
	at(cast, eyeAt, function()
		inkFlash(cast, centre + UP * 4, 10)
		speciesBurst(cast, "EyeDrain", { at = centre + UP * 3, size = 72, color = { emissive = ART.plumHot, dark = ART.dark } }, { "Impact", "SmokeLinger" })
	end)
	at(cast, R, function()
		inkFlash(cast, socketOf(cast), 6)
	end)
end

-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- The hook: ink pools (ground Mark CastVerbs from the server op `ink`), drawn per pool for its lifetime
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local recentCasts = {} -- castId -> os.clock() of a finished S28 cast (late plants of its last part)

local function newPool(id, pos, radius, life, floorY)
	if pools[id] then
		return
	end
	local function part(shape, material, color)
		local p = Instance.new("Part")
		p.Shape = shape
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Material = material
		p.Color = color
		p.CFrame = PARK
		p.Parent = getFolder()
		return p
	end
	local disc = part(Enum.PartType.Cylinder, Enum.Material.SmoothPlastic, ART.ink)
	disc.Reflectance = 0.05
	local rim = part(Enum.PartType.Cylinder, Enum.Material.Neon, ART.deep)
	local bubbles = {}
	for i = 1, 2 do
		bubbles[i] = part(Enum.PartType.Ball, Enum.Material.SmoothPlastic, ART.sheen)
	end
	pools[id] = { pos = pos, radius = radius or 8, born = serverNow(), untilAt = serverNow() + (life or 6), floorY = floorY or pos.Y, disc = disc, rim = rim, bubbles = bubbles }
	stats.pools += 1
end

local function dropPool(id)
	local pool = pools[id]
	if not pool then
		return
	end
	for _, p in { pool.disc, pool.rim, table.unpack(pool.bubbles) } do
		p:Destroy()
	end
	pools[id] = nil
end

local function stepPools()
	local now = serverNow()
	for id, pool in pools do
		if now > pool.untilAt then
			dropPool(id)
			continue
		end
		local pos, r = pool.pos, pool.radius
		local inU = smooth(math.clamp((now - pool.born) / 0.25, 0, 1))
		local outU = math.clamp((pool.untilAt - now) / 0.6, 0, 1)
		if pool.drain then
			-- drained: slides toward the caster and shrinks
			local u = smooth(math.clamp((now - pool.drain.at) / 0.5, 0, 1))
			pos = pool.pos:Lerp(pool.drain.to, u)
			r *= 1 - 0.85 * u
		end
		local show = inU * outU
		-- Phase 5 fix (frame time): the disc and rim are re-placed only when they change (growing or draining)
		local dd = r * 2 * (0.6 + 0.4 * inU)
		if pool.lastD ~= dd or pool.lastPos ~= pos then
			pool.lastD, pool.lastPos = dd, pos
			local flat = CFrame.new(pos + UP * 0.08) * CFrame.Angles(0, 0, rad(90))
			pool.disc.Size = Vector3.new(0.1, dd, dd)
			pool.disc.CFrame = flat
			pool.rim.Size = Vector3.new(0.05, dd + 0.5, dd + 0.5)
			pool.rim.CFrame = flat * CFrame.new(-0.04, 0, 0)
		end
		-- law 11 over the whole disc (K3 samples across both diameters), not only its centre (full1: an 8-stud pool whose
		-- centre sat outside a warning stayed opaque inside it for 1.5 s)
		local f = math.min(law11Factor(pos, pool.floorY), partFactor(pool.rim, pool.floorY))
		pool.disc.Transparency = 1 - 0.95 * show * f
		pool.rim.Transparency = 1 - 0.85 * show * f
		for i, b in pool.bubbles do
			local u = ((now * 0.8 + i * 0.5) % 1)
			local a = i * 2.4 + pool.born
			local h = math.sin(math.pi * u)
			b.Size = Vector3.new(1.4, 0.9, 1.4) * h * show
			b.CFrame = CFrame.new(pos + Vector3.new(math.cos(a), 0, math.sin(a)) * (r * 0.45) + UP * (0.2 + 0.3 * h))
			-- Legacy-29 P2 (11 Dec): each bubble sits r * 0.45 off the pool centre, so it can stand inside a warning the
			-- centre misses (final crowd: an own "Part" opaque for 14 samples at Reduced); test the bubble itself too.
			b.Transparency = 1 - (if f < 1 then f else partFactor(b, pool.floorY)) * show
		end
	end
	for id, at_ in recentCasts do
		if os.clock() - at_ > 3 then
			recentCasts[id] = nil
		end
	end
end

-- A pool strike (phase "strike", ink = id): a 9-tall tentacle whips up out of that pool toward the cast's footprint.
local function poolStrike(cast, pos)
	if not cast or cast.ended then
		return
	end
	local t0 = clockOf(cast)
	local floorP = Vector3.new(pos.X, cast.floorY, pos.Z)
	local target = (cast.fp and cast.fp.origin) or (cast.casterFloor + cast.dir * 16)
	local facing = unitFlat(target - floorP, cast.dir)
	local tn = shapeTentacle(newTentacle(cast, if qualityOf(cast) == "Reduced" then 4 else 6, 10, 1.9, if qualityOf(cast) == "Reduced" then 2 else 4), 1.6, -0.3)
	local goneAt = math.min(cast.k.tailUntil, t0 + 0.75)
	local across = acrossView(floorP, facing)
	tentacleRise(cast, tn, function()
		-- whips up out of its pool, curling across the view and leaning toward the cast's footprint
		return standFrame(floorP, across, facing, rad(18))
	end, t0, 0.1, t0 + 0.25, -0.6, 3.4, 0.8, goneAt - 0.25, goneAt, 0)
	speciesBurst(cast, "InkSplat", { at = floorP, size = 24, color = { emissive = ART.saturated, dark = ART.dark } }, { "Impact", "RubbleSpray" })
	stats.poolStrikes += 1
end

local function onVerb(payload)
	if payload.verb ~= "Mark" or type(payload.targets) ~= "table" then
		return
	end
	local cast = payload.castId and casts[payload.castId]
	if not cast and not (payload.castId and recentCasts[payload.castId]) then
		return -- another species' marks
	end
	for _, target in payload.targets do
		local pos = target.from or target.to
		if target.enemyId ~= nil or typeof(pos) ~= "Vector3" then
			continue
		end
		if target.phase == "strike" and target.ink ~= nil then
			if not target.skipped then
				poolStrike(cast, pos)
			end
		elseif target.ground and target.echo ~= nil then
			if target.phase == "apply" then
				newPool(target.echo, pos, target.radius, (target.duration and target.duration > 0) and target.duration or 6, pos.Y)
			elseif target.phase == "detonate" then
				local pool = pools[target.echo]
				if pool and target.drain and not target.skipped and typeof(payload.origin) == "Vector3" then
					pool.drain = { at = serverNow(), to = Vector3.new(payload.origin.X, pool.pos.Y, payload.origin.Z) }
					pool.untilAt = math.min(pool.untilAt, serverNow() + 0.55)
					stats.drains += 1
				else
					dropPool(target.echo)
				end
			end
		end
	end
end
-- ════════════════════════════════════════════════════════════════════════════════════════════════
-- Cast lifecycle (on the cast clock; casts end on it, never on a real-time net, G19)
-- ════════════════════════════════════════════════════════════════════════════════════════════════
local function endCast(cast)
	if cast.ended then
		return
	end
	cast.ended = true
	-- Hand every pooled segment still inside the ink Model back to the pool folder before the Model is destroyed. The
	-- Cast Director's End may already have released the handles (Pool.ReleaseCast by castId), so test where the part is,
	-- not h.released: a released part left in the Model would be destroyed with it and poison the pool's free list.
	for h, parent in cast.kitParented or {} do
		local part = h.Part
		if part and part.Parent and table.find(cast.models or {}, part.Parent) then
			pcall(function()
				part.Parent = kitHome or parent
			end)
		end
	end
	cast.kitParented = nil
	for _, h in cast.handles do
		camClearHandle(h)
		pcall(function()
			h:Release()
		end)
	end
	table.clear(cast.handles)
	for _, h in cast.vols or {} do
		pcall(Flip.VolumeEnd, h) -- soft ink: stop emitting on the cast clock; live particles play out
	end
	cast.vols = nil
	if cast.soft then
		Soft.End(cast.soft)
		cast.soft = nil
	end
	freeOwn(cast) -- parks the form parts back in the folder first, so destroying a form's Model keeps them
	for _, form in cast.forms do
		form.dead = true
		if form.model then
			form.model:Destroy()
			form.model = nil
		end
	end
	table.clear(cast.forms)
	for _, model in cast.models or {} do
		model:Destroy()
	end
	if cast.sky then
		pcall(function()
			cast.sky:Pop() -- idempotent: the Q's sky element pops it at the tail; a canceled cast pops it here
		end)
		cast.sky = nil
	end
	stats.active -= 1
	recentCasts[cast.id] = os.clock() -- late pool plants of its last part still draw
	task.delay(0.1, function()
		casts[cast.id] = nil
	end)
end

local function directionOf(k, fp, origin)
	local d = typeof(fp.direction) == "Vector3" and fp.direction
		or (fp.parts and fp.parts[1] and typeof(fp.parts[1].direction) == "Vector3" and fp.parts[1].direction)
		or (typeof(k.direction) == "Vector3" and k.direction)
		or nil
	if not d and type(k.movement) == "table" and typeof(k.movement.from) == "Vector3" and typeof(k.movement.to) == "Vector3" then
		d = k.movement.to - k.movement.from
	end
	if not d and fp.origin and origin then
		d = fp.origin - origin
	end
	return unitFlat(d or -Vector3.zAxis)
end

local function begin(payload)
	local k = payload.abilityKit
	if casts[payload.castId] then
		return
	end
	local caster = type(k.caster) == "table" and k.caster or {}
	local fp = k.footprint or {}
	local partsInfo = k.parts or {}
	local hook = type(k.hook) == "table" and k.hook or {}
	local cast = {
		id = payload.castId,
		k = k,
		payload = payload,
		slot = k.slot,
		beat = k.beat,
		finisher = k.finisher,
		fp = fp,
		parts = partsInfo,
		palette = ART,
		casterKind = caster.kind or (if payload.actor == "Player" then "avatar" else "pet"),
		userId = caster.userId or payload.ownerId,
		speciesId = k.speciesId,
		info = { windupAt = k.windupAt, releaseAt = k.releaseAt, contactAt = k.contactAt, tailUntil = k.tailUntil, parts = partsInfo },
		events = {},
		elements = {},
		handles = {},
		own = {},
		forms = {},
		ownCount = 0,
	}
	local origin = typeof(payload.origin) == "Vector3" and payload.origin or (fp.origin or Vector3.zero)
	cast.floorY = (fp.origin and fp.origin.Y) or (fp.parts and fp.parts[1] and fp.parts[1].origin.Y) or (origin.Y - 3)
	cast.casterFloor = floorAt(cast, Vector3.new(origin.X, cast.floorY, origin.Z))
	cast.dir = directionOf(k, fp, origin)
	if cast.casterKind == "pet" then
		cast.model = companion(cast.userId, cast.speciesId)
	end
	qualityOf(cast) -- pin the quality at acceptance (the local player's Reduced Effects wins)
	casts[cast.id] = cast
	stats.casts += 1
	stats.active += 1
	local script_ = M[cast.slot]
	if script_ then
		local ok, err = pcall(script_, cast)
		if not ok then
			warn("[S28] " .. tostring(cast.slot) .. ": " .. tostring(err))
		end
	end
	table.sort(cast.events, function(a, b)
		return a.at < b.at
	end)
end

local function step()
	refreshWarnings()
	camRefresh()
	for _, cast in casts do
		if not cast.ended then
			local t = clockOf(cast)
			while cast.events[1] and t >= cast.events[1].at do
				local ev = table.remove(cast.events, 1)
				local ok, err = pcall(ev.fn)
				if not ok then
					warn("[S28] event: " .. tostring(err))
				end
			end
			for i = #cast.elements, 1, -1 do
				local ok, alive = pcall(cast.elements[i], t)
				if not ok then
					warn("[S28] element: " .. tostring(alive))
					table.remove(cast.elements, i)
				elseif not alive then
					table.remove(cast.elements, i)
				end
			end
			segFlush()
			if cast.soft then
				Soft.Flush(cast.soft, t)
			end
		end
	end
	for _, cast in casts do
		if not cast.ended then
			law11Pass(cast)
			camPass(cast)
			if clockOf(cast) > cast.k.tailUntil + 0.15 then
				endCast(cast)
			end
		end
	end
	stepPools()
	law11Sweep(casts, pools)
	for _, pool in pools do
		camPart(pool.disc)
		camPart(pool.rim)
		for _, b in pool.bubbles do
			camPart(b)
		end
	end
	camSweep()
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
	if kind == "CastVerb" then
		local ok, err = pcall(onVerb, payload)
		if not ok then
			warn("[S28] verb: " .. tostring(err))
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

local MESHES = { "BeamCylinder", "RingWall", "RingTorus", "GlassPane" }

local started = false
function Species.Start()
	if started then
		return
	end
	started = true
	local net = ReplicatedStorage:WaitForChild("EchowingNet")
	local remote = net:WaitForChild("CastFX")
	remote.OnClientEvent:Connect(onEvent)
	-- The pet performance is written just before render, after PetController's pose and BodyPlanPose. The avatar's
	-- body belongs to the universal avatar cast clip: S28 writes no avatar joints; its jets and tentacles start at the hand.
	RunService:BindToRenderStep("InkwakeCastPose", Enum.RenderPriority.Character.Value + 2, function()
		if next(casts) or next(hiddenModels) then
			performPets()
		end
	end)
	-- a manual F's follower dives into its shadow too (Rework r1): hidden on this client after every other pose write
	RunService:BindToRenderStep("InkwakeDiveHide", Enum.RenderPriority.Character.Value + 3, function()
		for model in diveHide do
			if model.Parent then
				local list = diveParts[model]
				if not list then
					list = {}
					for _, d in model:GetDescendants() do
						if d:IsA("BasePart") then
							table.insert(list, d)
						end
					end
					diveParts[model] = list
				end
				for _, d in list do
					d.LocalTransparencyModifier = 1
				end
			else
				diveHide[model] = nil
			end
		end
	end)
	RunService.Heartbeat:Connect(function()
		if next(casts) or next(pools) then
			step()
		end
	end)
	local function warm()
		task.spawn(function()
			pcall(Pool.Prewarm, MESHES, 2)
		end)
		pcall(Flip.Preload, {
			{ SPECIES_LIB, "InkSplat" }, { SPECIES_LIB, "InkCurtain" }, { SPECIES_LIB, "InkBurst" },
			{ SPECIES_LIB, "InkSwirl" }, { SPECIES_LIB, "AbyssSea" }, { SPECIES_LIB, "EyeDrain" },
			{ "Energy", "Starburst" }, { "Impact", "ImpactFlash" }, { "Impact", "DustSkirt" }, { "Impact", "SkidDust" },
			{ "Impact", "RubbleSpray" }, { "Impact", "DustColumn" }, { "Impact", "SmokeLinger" }, { "Impact", "ShockRingGround" },
		})
	end
	warm()
end

-- Studio probes.
function Species.Debug()
	local out = { stats = table.clone(stats), casts = {}, cues = {} }
	for id, cast in casts do
		table.insert(out.casts, {
			id = id, slot = cast.slot, beat = cast.beat, kind = cast.casterKind, events = #cast.events, elements = #cast.elements,
			handles = #cast.handles, own = cast.ownCount, forms = #cast.forms, quality = cast.q, hideFrom = cast.hideFrom,
			hideTo = cast.hideTo, strike = cast.strike and cast.strike.index or nil, seq = cast.seq,
		})
	end
	for key, cue in cues do
		out.cues[key] = { forms = cue.forms, armed = cue.armed, untilAt = cue.untilAt }
	end
	return out
end

local studioOwner = IS_STUDIO and localPlayer and localPlayer:FindFirstChild("InkwakeStudioBridge")
if not studioOwner then
	Species.Start()
	if IS_STUDIO and localPlayer then
		local bridge = Instance.new("BindableFunction")
		bridge.Name = "InkwakeStudioBridge"
		bridge.OnInvoke = function(command, args)
			if command == "debug" then
				return Species.Debug()
			elseif command == "bench" then
				-- Cost of one pet re-pose (the E paw before the shift), averaged over `n` calls on a live S28 pet.
				local model = companion(localPlayer.UserId, KIT_ID)
				if not model then
					return { error = "no S28 companion" }
				end
				local fake = { slot = "E", info = { windupAt = 0, releaseAt = 0.75, contactAt = 1.4, tailUntil = 2.6 }, hideFrom = 0.3, hideTo = 2.2, k = {} }
				local n = (args and args.n) or 200
				local deltas = performPet(fake, 0.2)
				local t0 = os.clock()
				for _ = 1, n do
					repose(model, deltas)
				end
				local each = (os.clock() - t0) / n * 1e6
				local rig = rigFor(model)
				return { microsPerPet = each, fivePets = each * 5, rig = rig and rig.kind or "none" }
			elseif command == "rig" then
				local model = companion(localPlayer.UserId, KIT_ID)
				local rig = model and rigFor(model)
				local mapped = {}
				for channel, entries in (rig and rig.map) or {} do
					local names = {}
					for _, e in entries do
						table.insert(names, e.bone.Name .. (if e.driven then "*" else ""))
					end
					mapped[channel] = table.concat(names, ",")
				end
				return { model = model and model:GetFullName(), kind = rig and rig.kind, mapped = mapped }
			elseif command == "forms" then
				-- Part counts per form (budget check without a cast).
				local out = {}
				for name, def in FORMS do
					out[name] = { segments = #def.segs, height = def.height }
				end
				return out
			elseif command == "resetStats" then
				stats.poseMicros, stats.poseFrames, stats.poseMaxMicros, stats.peakOwnParts = 0, 0, 0, stats.ownParts
				stats.law11Faded, stats.forms, stats.strikes, stats.hiddenFrames = 0, 0, 0, 0
				return true
			end
			return nil
		end
		bridge.Parent = localPlayer
	end
end

return Species
