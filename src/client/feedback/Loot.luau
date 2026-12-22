--!nonstrict

-- Loot presenter (build/phases/15a §3, §6, §7; catalog rows L1, L3, L4, L5).
--
--   Loot.Present(receipt)   KillReward, ChestReady, ChestOpened (routed by FeedbackDirector)
--   Loot.DebugState()       pool, stream, card and carry counts for captures
--
-- L1 KillReward   15-30 pieces (8 when reduced) burst out of receipt.origin into a loose 2.4-4.8 stud
--                 ring: bold gold-brass coins (ink outline + Neon emblem) and flat violet Power stars
--                 (camera-facing 12-point sprites with ink outline and soft glow). Each piece hops,
--                 bounces once or twice, rests 0.22-0.62 s spinning and bobbing, then homes onto the
--                 moving torso along a smooth quadratic Bezier arc with a decoupled non-rotating
--                 tapered trail that fades out cleanly after shrink-in. Pickups are staggered
--                 (A 02:15.1-02:16.0). Each arrival releases its share of the Store hold, pops
--                 FB_Loot_PickupPop at the torso. RewardHud scores the first arrival and flights. After the last
--                 piece, or 2 s, ReleaseAll.
-- L3 ChestReady   After CHEST_DELAY: FB_Loot_ChestBeam and the landing thud at origin. The latch follows on the crack beat.
-- L3 ChestOpened  FB_Loot_ChestBeam again with FB_Loot_ChestOpen, 10-18 gem pieces that spill and
--                 magnetize (presentation only, full bag too), and one pack card per wrapper. The card
--                 is a SurfaceGui of the pack's wrapper art on a small transparent block: it is tossed
--                 out of the chest onto the ground beside it, rests there turning with the PackShimmer
--                 loop, then picks itself up and flies to the avatar with a white trail (no input,
--                 any distance) and joins the orbit; "+<Pack>" pops over the avatar in the pack's
--                 rarity colour. Ref Fresh 05:55.8 open → 05:56.2 on the ground → 05:56.95 lifts →
--                 05:57.2 at the avatar → 05:57.4 label; A 02:44.2 → 02:45.6 → 02:45.9.
-- L4 carry        Carried pack cards orbit the avatar at torso height, evenly spaced and facing out
--                 (edge-on at the sides), one lap per 3.6 s (ref Fresh 06:08-06:12, 2 cards at 2/5),
--                 while the HUD shows revealed packs and where to secure them.
-- L5 capacity     ChestOpened with no new wrappers while BagFull leaves a spinning violet-blue orb
--                 on the ground for ORB_LIFE seconds. The warning text is the server Notice.
--
-- Every piece is anchored with CanCollide, CanQuery and CanTouch off and no physics. Motion is
-- integrated per frame on Heartbeat and written with one workspace:BulkMoveTo. Released pieces
-- are hidden and parked below the map. Labels are WorldText floaters (stud-sized root, role
-- MaxDistance). Reduced effects: 8 pieces, no trails, no star pulse or bob, same timing.

local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Contract = require(ReplicatedStorage.Shared.Net.FeedbackContract)
local RewardHud = require(script.Parent.RewardHud)
local Pools = require(script.Parent.Pools)
local Settings = require(script.Parent.Settings)
local Sound = require(script.Parent.Sound)
local Store = require(script.Parent.Store)
local VfxPlayer = require(script.Parent.Parent.controllers.VfxPlayer)
local BossChest = require(script.Parent.BossChest)
local VfxTemplates = require(script.Parent.VfxTemplates)
local WorldText = require(script.Parent.WorldText)

local Loot = {}

-- ── Constants ──────────────────────────────────────────────────────────────────────────────────

Loot.PieceCap = 60
local MIN_PIECES, MAX_PIECES, REDUCED_PIECES = 15, 30, 8
local POWER_SHARE = 0.4 -- reference A 02:14.4: roughly two bundles per star

-- Burst (A 02:14.0-02:14.6): a low, close ring around the kill.
local SPAWN_HEIGHT = 0.9 -- studs above the floor at the origin
local SPAWN_JITTER = 0.35
local LAUNCH_UP = { 10, 16 } -- studs/s, lively arc above the spawn
local LAUNCH_REACH = { 2.4, 4.8 } -- studs radial
local GRAVITY = 44 -- studs/s²
local DRAG = 3.8 -- horizontal, 1/s: most of the spread lands in the first 0.25 s
local BURST_TIME_SCALE = 1.45 -- sim runs faster than real time so the hop reads snappy (~0.35-0.5 s)
local BOUNCE = 0.38 -- vertical restitution
local BOUNCE_MIN = 1.6 -- studs/s: a slower rebound settles instead
local MAX_BOUNCES = 2
local GROUND_SLIDE = 0.45 -- horizontal speed kept per bounce
local SPAWN_POP = 0.14 -- scale-in time with punchy overshoot
local POP_FROM = 0.2
local LAND_PULSE = 0.14 -- brief squash/bounce feel on landing

-- Rest and collection (A 02:14.6-02:16.0).
local REST_TIME = { 0.22, 0.62 }
local COLLECT_BY = 1.45 -- latest seek start after spawn, keeps arrivals inside Store.HoldMax
local SEEK_TIME_BASE = 0.28 -- seconds at zero distance
local SEEK_TIME_PER_STUD = 0.013 -- extra flight time per stud of distance
local SEEK_TIME_RANGE = { 0.30, 0.58 } -- clamped Bezier flight duration
local SEEK_ARC_UP = { 1.8, 3.4 } -- upward Bezier control-point lift
local SEEK_ARC_SIDE = 2.4 -- sideways Bezier arc spread so pieces fan cleanly
local SEEK_POP_SCALE = 0.16 -- brief lift-off pop before zooming in
local SEEK_SHRINK_FROM = 0.80 -- normalized u where piece shrinks into torso
local SEEK_TRAIL_CUT = 0.88 -- normalized u where trail stops emitting to fade cleanly
local TARGET_OFFSET = Vector3.new(0, 0.4, 0) -- torso
local MAX_DT = 1 / 20
local POP_GAP = 0.09

-- Coin (restyle: "Cash icons tumble as brass coins").
local COIN_DIAMETER, COIN_THICK = 1.22, 0.24
local COIN_LIFT = 0.68 -- centre above the floor at rest (upright coin, radius + outline)
local COIN_TILT = math.rad(14)
local COIN_SPIN = { air = 12, rest = 4.2, seek = 14 } -- yaw rad/s
local COIN_FLIP = { 7, 11 } -- end-over-end rad/s while airborne
local COIN_SETTLE = 10
local COIN_BOB, COIN_BOB_RATE = 0.10, 5.5

-- Power star sprite.
local STAR_SIZE = 1.0 -- studs (BillboardGui scale size)
local STAR_MAX_DISTANCE = 60
local STAR_LIFT = 0.65
local STAR_SPIN = { air = 420, rest = 80, seek = 300 } -- degrees/s, screen plane
local STAR_BOB, STAR_BOB_RATE = 0.12, 5
local STAR_PULSE, STAR_PULSE_RATE = 0.08, 9
local STAR_TEXTURE = 128
local STAR_POINTS = 12
local STAR_TIP, STAR_INNER, STAR_OUTLINE = 0.8, 0.44, 0.085 -- normalized to the half-size
local SPIN_EASE = 6

local TRAIL_LIFE = 0.20
local TRAIL_FADE_HOLD = 0.22 -- lets the ribbon finish fading out after arrival with no hard cut

local GEM_SIZE = Vector3.new(0.5, 0.5, 0.5)
local GEM_LIFT = 0.3
local ORB_SIZE = 1.8
local GEM_COUNT = { 10, 18 }
local GEM_REDUCED = 6
local GEM_REACH = { 1.5, 4.5 }
local GEM_UP = { 9, 14 }
local GEM_STREAM_AT = { 0.9, 1.35 } -- seconds after the chest opens; arrival lands by ~2 s
-- Catalog L3: K.O. ring to chest landing is A 02:42.8 -> 02:43.2 and Fresh 05:54.3 -> 05:54.8
-- (stepped at 0.05 s). RewardProps lands the chest at this moment, so the beam fires on contact.
local CHEST_DELAY = 0.4
Loot.ChestDelay = CHEST_DELAY
local CARD_TOSS = 0.35 -- out of the chest onto the ground: Fresh 05:55.8 open → 05:56.2 lying there
local CARD_TOSS_UP = 3.5 -- arc height, studs
local CARD_REACH = { 3, 4.5 } -- studs from the chest centre, toward the avatar's side
local CARD_REST = 0.75 -- Fresh 05:56.2 → 05:56.95, even with the avatar beside it
local CARD_STAGGER = 0.15
local CARD_SEEK = { 0.25, 0.8 } -- flight time, Fresh 05:56.95 → 05:57.2 from ~4 studs; longer from afar
local CARD_SEEK_SPEED = 40 -- studs/s before the clamp
local CARD_SNAP = 140 -- studs: farther than this the card simply appears in the orbit
local CARD_LABEL_DELAY = 0.2 -- Fresh 05:57.2 → 05:57.4, A 02:45.7 → 02:45.9
local CARD_LABEL_LIFE = 1.1
local CARD_SIZE = Vector3.new(1.3, 1.95, 0.05) -- 2:3 pack card, about torso height (ref 06:10)
local CARD_LIFT = 1.25 -- block centre above the floor while it rests
local CARD_LEAN = math.rad(28) -- leans back while resting (ref 05:56.2-05:56.9)
local CARD_REST_SPIN = 1.4 -- rad/s
local CARD_PPS = 110 -- SurfaceGui pixels per stud: fixed density
local CARD_MAX_DISTANCE = 120 -- studs; finite world-UI cutoff
local ORBIT_RADIUS = 2.6 -- studs from the root (ref 06:08-06:12: just outside the arms)
local ORBIT_HEIGHT = -0.15 -- torso height, relative to the HumanoidRootPart
local ORBIT_SPEED = 2 * math.pi / 3.6 -- one lap per 3.6 s (ref 06:08.0 → 06:11.6)
local ORBIT_BOB = 0.12
local ORBIT_TILT = math.rad(6)
local ORBIT_EASE = 6 -- 1/s: slots slide to their new spacing when the count changes
local MAX_ORBIT_CARDS = 10
local ORB_LIFE = 6

local C = Contract.Colors
local BLUE_VIOLET = Color3.fromRGB(122, 112, 255)
local INK = Color3.fromHex("122030")
local BRASS = Color3.fromHex("E59A18")
local BRASS_LIGHT = Color3.fromHex("FFD43B")
local EMBLEM = Color3.fromHex("FFF8CC")
local COIN_TRAIL_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromHex("FFFDF0")),
	ColorSequenceKeypoint.new(0.35, Color3.fromHex("FFE066")),
	ColorSequenceKeypoint.new(1, Color3.fromHex("F5A623")),
})
local STAR_TRAIL_COLOR = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
	ColorSequenceKeypoint.new(0.35, Color3.fromRGB(226, 184, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 92, 255)),
})
local POWER = C.Power -- #A57AEB
local POWER_LIGHT = Color3.fromRGB(226, 206, 255)
local POWER_GLOW = Color3.fromRGB(198, 160, 255)

local LIFT = { cash = COIN_LIFT, power = STAR_LIFT, gem = GEM_LIFT, orb = ORB_SIZE / 2 + 0.3 }
local RIG_OF = { cash = "coin", power = "star", gem = "solid", orb = "solid" }

-- ── State ──────────────────────────────────────────────────────────────────────────────────────

local random = Random.new()
local player = Players.LocalPlayer
local folder: Folder? = nil
local pool
local streams = {} -- kill streams awaiting arrivals
local flows = {} -- chest pack cards: toss, rest, seek
local orbitCards = {} -- { part, offset } carried pack cards circling the avatar
local backHolders = 0 -- cards still on the ground or in flight (not yet orbiting)
local lastPop = 0
local started = false
local packTextures: any = nil
local Catalog = require(ReplicatedStorage.Shared.Pets.PackCatalog)
local starContent: any = nil -- Content for the generated star, false when unavailable
local starImage: any = nil -- keeps the EditableImage alive
local reducedNow = false
local moveParts, moveFrames = {}, {}
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local counts = { kills = 0, chestReady = 0, chestOpened = 0, orbs = 0, arrivals = 0, aborted = 0 }

local function container(): Instance
	if folder and folder.Parent then
		return folder
	end
	local world = workspace:FindFirstChild("FeedbackWorld")
	if not world then
		world = Instance.new("Folder")
		world.Name = "FeedbackWorld"
		world.Parent = workspace
	end
	folder = world:FindFirstChild("Loot")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Loot"
		folder.Parent = world
	end
	return folder
end

local function quality(): number
	return Settings.Quality()
end

local function reduced(): boolean
	return Settings.Reduced()
end

local function range(pair): number
	return random:NextNumber(pair[1], pair[2])
end

local function backOut(t: number): number
	local c1 = 1.70158
	local u = t - 1
	return 1 + (c1 + 1) * u * u * u + c1 * u * u
end

local function parkFrame(): CFrame
	-- Below the map but above the destroy height.
	return CFrame.new(0, workspace.FallenPartsDestroyHeight + 60, 0)
end

local function avatar()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root, humanoid, character
	end
	return nil, nil, character
end

local function refreshRayFilter()
	local ignore = { container() }
	local world = workspace:FindFirstChild("FeedbackWorld")
	if world then
		table.insert(ignore, world)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	rayParams.FilterDescendantsInstances = ignore
end

-- Floor height under a point. Skips characters (players and enemies) and non-colliding parts.
local function groundY(at: Vector3, fallback: number?): number
	local from = at + Vector3.new(0, 3, 0)
	for _ = 1, 3 do
		local hit = workspace:Raycast(from, Vector3.new(0, -60, 0), rayParams)
		if not hit then
			break
		end
		local model = hit.Instance:FindFirstAncestorOfClass("Model")
		if model and model:FindFirstChildOfClass("Humanoid") then
			rayParams:AddToFilter(model)
		else
			return hit.Position.Y
		end
	end
	return fallback or at.Y - 2
end

local function playVfx(name: string, frame: CFrame, options)
	options = options or {}
	options.quality = options.quality or quality()
	local ok, handle = pcall(VfxPlayer.Play, name, frame, options)
	return if ok then handle else nil
end

local function pop(root: BasePart?, _humanoid)
	if not root then
		return
	end
	local clock = os.clock()
	if clock - lastPop < POP_GAP then
		return
	end
	lastPop = clock
	playVfx("FB_Loot_PickupPop", CFrame.new(root.Position + TARGET_OFFSET), { scale = 0.65 })
end

-- ── Star art ───────────────────────────────────────────────────────────────────────────────────

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Fill colour along the radius: pale core, violet body, deeper rim (A 02:15.4 close crop).
local FILL_STOPS = {
	{ 0, 255, 250, 255 },
	{ 0.22, 238, 220, 255 },
	{ 0.5, 182, 136, 242 },
	{ 1, 120, 70, 200 },
}

local function fillAt(g: number): (number, number, number)
	for index = 2, #FILL_STOPS do
		local hi = FILL_STOPS[index]
		if g <= hi[1] or index == #FILL_STOPS then
			local lo = FILL_STOPS[index - 1]
			local t = math.clamp((g - lo[1]) / (hi[1] - lo[1]), 0, 1)
			return mix(lo[2], hi[2], t), mix(lo[3], hi[3], t), mix(lo[4], hi[4], t)
		end
	end
	return 255, 255, 255
end

-- Straight-alpha 12-point star: soft rayed halo, ink outline, radial violet fill. The star is
-- folded into one 15° sector, so each pixel measures against a single edge.
local function drawStar(size: number): buffer
	local pixels = buffer.create(size * size * 4)
	local sector = math.pi / STAR_POINTS
	local vx, vy = STAR_INNER * math.cos(sector), STAR_INNER * math.sin(sector)
	local ex, ey = vx - STAR_TIP, vy
	local edge2 = ex * ex + ey * ey
	local px = 2 / size
	local ir, ig, ib = INK.R * 255, INK.G * 255, INK.B * 255
	local hr, hg, hb = POWER_GLOW.R * 255, POWER_GLOW.G * 255, POWER_GLOW.B * 255
	for y = 0, size - 1 do
		local v = (y + 0.5) / size * 2 - 1
		for x = 0, size - 1 do
			local u = (x + 0.5) / size * 2 - 1
			local r = math.sqrt(u * u + v * v)
			local a = math.atan2(v, u) % (2 * sector)
			if a > sector then
				a = 2 * sector - a
			end
			local qx, qy = r * math.cos(a), r * math.sin(a)
			local t = math.clamp(((qx - STAR_TIP) * ex + qy * ey) / edge2, 0, 1)
			local dx, dy = qx - (STAR_TIP + ex * t), qy - ey * t
			local dist = math.sqrt(dx * dx + dy * dy)
			local inside = ex * qy - ey * (qx - STAR_TIP) > 0
			local sd = if inside then -dist else dist
			-- Halo: soft falloff with faint rays on the spikes.
			local fall = math.clamp((1 - r) / 0.7, 0, 1)
			local haloA = 0.6 * fall * fall * (0.6 + 0.4 * math.cos(a * STAR_POINTS))
			local cr, cg, cb, ca = hr, hg, hb, haloA
			-- Outline over halo.
			local outlineA = math.clamp((STAR_OUTLINE - sd) / px + 0.5, 0, 1)
			if outlineA > 0 then
				local na = outlineA + ca * (1 - outlineA)
				cr = (ir * outlineA + cr * ca * (1 - outlineA)) / na
				cg = (ig * outlineA + cg * ca * (1 - outlineA)) / na
				cb = (ib * outlineA + cb * ca * (1 - outlineA)) / na
				ca = na
			end
			-- Fill over outline.
			local fillA = math.clamp(-sd / px + 0.5, 0, 1)
			if fillA > 0 then
				local fr, fg, fb = fillAt(r / STAR_TIP)
				local na = fillA + ca * (1 - fillA)
				cr = (fr * fillA + cr * ca * (1 - fillA)) / na
				cg = (fg * fillA + cg * ca * (1 - fillA)) / na
				cb = (fb * fillA + cb * ca * (1 - fillA)) / na
				ca = na
			end
			local offset = (y * size + x) * 4
			buffer.writeu8(pixels, offset, math.clamp(math.floor(cr + 0.5), 0, 255))
			buffer.writeu8(pixels, offset + 1, math.clamp(math.floor(cg + 0.5), 0, 255))
			buffer.writeu8(pixels, offset + 2, math.clamp(math.floor(cb + 0.5), 0, 255))
			buffer.writeu8(pixels, offset + 3, math.clamp(math.floor(ca * 255 + 0.5), 0, 255))
		end
	end
	return pixels
end

-- One shared runtime texture. Falls back to layered frames when EditableImage is unavailable
-- (for example the experience has not enabled the image APIs).
local function starTexture()
	if starContent ~= nil then
		return starContent
	end
	starContent = false
	local ok, result = pcall(function()
		local dims = Vector2.new(STAR_TEXTURE, STAR_TEXTURE)
		local image = AssetService:CreateEditableImage({ Size = dims })
		if not image then
			return nil
		end
		image:WritePixelsBuffer(Vector2.zero, dims, drawStar(STAR_TEXTURE))
		starImage = image
		return Content.fromObject(image)
	end)
	if ok and result then
		starContent = result
	end
	return starContent
end

local function layer(
	parent: Instance,
	size: number,
	color: Color3,
	transparency: number,
	rotation: number,
	round: boolean
)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(size, size)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency
	frame.BorderSizePixel = 0
	frame.Rotation = rotation
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = frame
	end
	frame.Parent = parent
	return frame
end

-- Returns the GuiObject that spins.
local function makeStarArt(holder: Instance): GuiObject
	local content = starTexture()
	if content then
		local label = Instance.new("ImageLabel")
		label.Name = "Star"
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.5)
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		local ok = pcall(function()
			label.ImageContent = content
		end)
		if ok then
			label.Parent = holder
			return label
		end
		label:Destroy()
	end
	-- Fallback: an 8-point star from two squares, ink outline under violet, pale core, soft glow.
	local spin = Instance.new("Frame")
	spin.Name = "Star"
	spin.AnchorPoint = Vector2.new(0.5, 0.5)
	spin.Position = UDim2.fromScale(0.5, 0.5)
	spin.Size = UDim2.fromScale(1, 1)
	spin.BackgroundTransparency = 1
	spin.Parent = holder
	layer(spin, 1, POWER_GLOW, 0.82, 0, true)
	layer(spin, 0.66, POWER_GLOW, 0.62, 0, true)
	for _, rotation in { 0, 45 } do
		layer(spin, 0.7, INK, 0, rotation, false)
	end
	for _, rotation in { 0, 45 } do
		layer(spin, 0.58, POWER, 0, rotation, false)
	end
	for _, rotation in { 0, 45 } do
		layer(spin, 0.32, POWER_LIGHT, 0, rotation, false)
	end
	layer(spin, 0.15, Color3.new(1, 1, 1), 0, 0, true)
	return spin
end

-- ── Piece rigs ─────────────────────────────────────────────────────────────────────────────────

local function newPart(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Locked = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Transparency = 1
	part.CFrame = parkFrame()
	part.Parent = container()
	return part
end

local function addTrail(part: BasePart, half: number, colorSeq: ColorSequence): Trail
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, half, 0)
	a0.Parent = part
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -half, 0)
	a1.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = TRAIL_LIFE
	trail.MinLength = 0.02
	trail.MaxLength = 0
	trail.Color = colorSeq
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.08),
		NumberSequenceKeypoint.new(0.3, 0.28),
		NumberSequenceKeypoint.new(0.75, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.25, 0.65),
		NumberSequenceKeypoint.new(0.7, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Brightness = 2
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = part
	return trail
end

-- Concentric cylinders sharing one CFrame: a bold dark cel outline, rich gold rim, bright gold face
-- and a luminous Neon inner emblem so coins pop clearly against bright grass. A separate invisible
-- non-rotating trail carrier prevents the coin's spin from twisting or kinking the ribbon.
local COIN_LAYERS = {
	{
		name = "Outline",
		thick = COIN_THICK - 0.05,
		diameter = COIN_DIAMETER + 0.18,
		color = INK,
		material = Enum.Material.SmoothPlastic,
	},
	{
		name = "Rim",
		thick = COIN_THICK,
		diameter = COIN_DIAMETER,
		color = BRASS,
		material = Enum.Material.SmoothPlastic,
	},
	{
		name = "Face",
		thick = COIN_THICK + 0.03,
		diameter = COIN_DIAMETER * 0.78,
		color = BRASS_LIGHT,
		material = Enum.Material.SmoothPlastic,
	},
	{
		name = "Emblem",
		thick = COIN_THICK + 0.06,
		diameter = COIN_DIAMETER * 0.42,
		color = EMBLEM,
		material = Enum.Material.Neon,
	},
}

local function buildCoin()
	local parts, sizes = {}, {}
	for _, spec in COIN_LAYERS do
		local part = newPart("LootCoin" .. spec.name)
		part.Shape = Enum.PartType.Cylinder
		part.Material = spec.material
		part.Size = Vector3.new(spec.thick, spec.diameter, spec.diameter)
		part.Color = spec.color
		part.Reflectance = 0
		table.insert(parts, part)
		table.insert(sizes, part.Size)
	end
	local carrier = newPart("LootCoinTrail")
	carrier.Size = Vector3.new(0.1, 0.1, 0.1)
	return {
		parts = parts,
		sizes = sizes,
		trailCarrier = carrier,
		trail = addTrail(carrier, 0.20, COIN_TRAIL_COLOR),
		visible = true,
	}
end

local function buildStar()
	local carrier = newPart("LootStar")
	carrier.Size = Vector3.new(0.2, 0.2, 0.2)
	local gui = Instance.new("BillboardGui")
	gui.Name = "StarSprite"
	gui.Size = UDim2.fromScale(STAR_SIZE, STAR_SIZE)
	gui.MaxDistance = STAR_MAX_DISTANCE
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Adornee = carrier
	gui.Parent = carrier
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = holder
	local spin = makeStarArt(holder)
	return {
		parts = { carrier },
		sizes = { carrier.Size },
		gui = gui,
		scale = scale,
		spin = spin,
		trail = addTrail(carrier, 0.16, STAR_TRAIL_COLOR),
		visible = false, -- the carrier stays invisible; the sprite draws the star
	}
end

local function buildSolid()
	local part = newPart("LootPiece")
	return { parts = { part }, sizes = { part.Size }, visible = true }
end

local BUILD = { coin = buildCoin, star = buildStar, solid = buildSolid }

local SOLID_STYLE = {
	gem = function(part)
		part.Shape = Enum.PartType.Block
		part.Size = GEM_SIZE
		part.Material = Enum.Material.Neon
		part.Color = C.PaleIce
	end,
	orb = function(part)
		part.Shape = Enum.PartType.Ball
		part.Size = Vector3.one * ORB_SIZE
		part.Material = Enum.Material.Neon
		part.Color = BLUE_VIOLET
	end,
}

local function parkRig(rig)
	local park = parkFrame()
	for index, part in rig.parts do
		part.Transparency = 1
		part.Size = rig.sizes[index]
		part.CFrame = park
	end
	if rig.trailCarrier then
		rig.trailCarrier.CFrame = park
	end
	if rig.gui then
		rig.gui.Enabled = false
		rig.scale.Scale = 1
		rig.spin.Rotation = 0
	end
	if rig.trail then
		rig.trail.Enabled = false
		rig.trail:Clear()
	end
end

local function hideRigBody(rig)
	local park = parkFrame()
	for index, part in rig.parts do
		part.Transparency = 1
		part.Size = rig.sizes[index]
		part.CFrame = park
	end
	if rig.gui then
		rig.gui.Enabled = false
	end
	if rig.trail then
		rig.trail.Enabled = false
	end
end

local function rigAlive(rig): boolean
	for _, part in rig.parts do
		if not part:IsDescendantOf(workspace) then
			return false
		end
	end
	if rig.trailCarrier and not rig.trailCarrier:IsDescendantOf(workspace) then
		return false
	end
	return true
end

local function activate(piece, kind: string)
	local name = RIG_OF[kind]
	local rig = piece.rigs[name]
	if not (rig and rigAlive(rig)) then
		rig = BUILD[name]()
		piece.rigs[name] = rig
	end
	piece.rig = rig
	if name == "solid" then
		SOLID_STYLE[kind](rig.parts[1])
		rig.sizes[1] = rig.parts[1].Size
	end
	for _, part in rig.parts do
		part.Transparency = if rig.visible then 0 else 1
	end
	if rig.gui then
		rig.gui.Enabled = true
	end
	piece.appliedScale = 1
end

local function createPiece()
	return { rigs = {} }
end

local function resetPiece(piece)
	if piece.rig then
		parkRig(piece.rig)
	end
	piece.rig = nil
	piece.kind = nil
	piece.phase = nil
	piece.rec = nil
	piece.value = 0
	piece.collectAt = nil
	piece.restAt = nil
	piece.landAt = nil
	piece.shown = nil
	piece.fadeUntil = nil
	piece.seekP0 = nil
	piece.seekDur = nil
	piece.arcUp = nil
	piece.arcSide = nil
	piece.arcPerp = nil
	piece.trailCut = nil
end

local function showPayout(rec)
	if rec.receipt then
		local receipt = rec.receipt
		rec.receipt = nil
		require(script.Parent.Floaters).RewardArrived(receipt)
	end
end

local function settlePiece(piece, silent: boolean?)
	local rec = piece.rec
	local kind = piece.kind
	piece.rec = nil
	if rec then
		if not rec.closed and piece.value > 0 then
			if not silent then
				showPayout(rec)
			end
			Store.Release(if kind == "power" then "Power" else "Cash", piece.value, rec.id)
		end
		rec.pending -= 1
	end
	if not silent and (kind == "cash" or kind == "power") then
		counts.arrivals += 1
		local root, humanoid = avatar()
		pop(root, humanoid)
	end
	if rec and rec.pending <= 0 and not rec.closed then
		rec.closed = true
		showPayout(rec)
		local index = table.find(streams, rec)
		if index then
			table.remove(streams, index)
		end
	end
end

local function finishPiece(piece, silent: boolean?)
	if piece.phase ~= "fade" then
		settlePiece(piece, silent)
	end
	pool:Release(piece)
end

local function evictPiece(_oldest, owner)
	-- Over the cap: prefer an already-settled fading trail, then oldest resting piece, then any non-orb.
	local chosen
	for _, piece in owner:Live() do
		if piece.phase == "fade" then
			chosen = piece
			break
		end
	end
	if not chosen then
		for _, piece in owner:Live() do
			if piece.phase == "rest" then
				chosen = piece
				break
			end
		end
	end
	if not chosen then
		for _, piece in owner:Live() do
			if piece.kind ~= "orb" then
				chosen = piece
				break
			end
		end
	end
	finishPiece(chosen or owner:Live()[1])
end

local function ensurePool()
	if not pool then
		pool = Pools.new({ cap = Loot.PieceCap, create = createPiece, reset = resetPiece, evict = evictPiece })
	end
	return pool
end

-- Launches one piece on a ballistic hop that lands `reach` studs out along `angle`.
local function spawnBurst(
	kind: string,
	from: Vector3,
	angle: number,
	reach: number,
	up: number,
	floor: number,
	rec,
	value: number
)
	local piece = ensurePool():Acquire()
	activate(piece, kind)
	local clock = os.clock()
	local lift = LIFT[kind]
	local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
	local landFloor = groundY(from + dir * reach, floor)
	if landFloor > from.Y - lift or math.abs(landFloor - floor) > 6 then
		landFloor = floor
	end
	local drop = math.max(0, from.Y - (landFloor + lift))
	local flight = (up + math.sqrt(up * up + 2 * GRAVITY * drop)) / GRAVITY
	local speed = reach * DRAG / (1 - math.exp(-DRAG * flight))
	piece.kind = kind
	piece.phase = "burst"
	piece.t0 = clock
	piece.pos = from
	piece.shown = from
	piece.vel = dir * speed + Vector3.new(0, up, 0)
	piece.floor = landFloor
	piece.lift = lift
	piece.bounces = 0
	piece.rec = rec
	piece.value = value
	piece.seed = random:NextNumber(0, math.pi * 2)
	piece.dir = if random:NextNumber() < 0.5 then -1 else 1
	piece.yaw = random:NextNumber(0, math.pi * 2)
	piece.roll = random:NextNumber(0, math.pi * 2)
	piece.yawRate = COIN_SPIN.air * piece.dir
	piece.rollRate = range(COIN_FLIP) * (if random:NextNumber() < 0.5 then -1 else 1)
	piece.spinDeg = random:NextNumber(0, 360)
	piece.spinRate = STAR_SPIN.air * piece.dir
	return piece
end

local function startSeek(piece, clock: number, target: Vector3)
	piece.phase = "seek"
	piece.seekT0 = clock
	piece.seekP0 = piece.shown or piece.pos
	piece.pos = piece.seekP0
	piece.trailCut = false
	local delta = target - piece.seekP0
	local dist = delta.Magnitude
	piece.seekDur = math.clamp(SEEK_TIME_BASE + dist * SEEK_TIME_PER_STUD, SEEK_TIME_RANGE[1], SEEK_TIME_RANGE[2])
	piece.arcUp = range(SEEK_ARC_UP)
	local flat = Vector3.new(delta.X, 0, delta.Z)
	if flat.Magnitude > 0.05 then
		piece.arcPerp = Vector3.new(-flat.Z, 0, flat.X).Unit
	else
		piece.arcPerp = Vector3.xAxis
	end
	piece.arcSide = random:NextNumber(-SEEK_ARC_SIDE, SEEK_ARC_SIDE)
	local rig = piece.rig
	local trail = rig.trail
	if trail and not reducedNow and (piece.kind == "cash" or piece.kind == "power") then
		if rig.trailCarrier then
			rig.trailCarrier.CFrame = CFrame.new(piece.pos)
		end
		trail:Clear()
		trail.Enabled = true
	end
end

local function applyScale(piece, s: number)
	if math.abs(s - piece.appliedScale) < 0.002 then
		return
	end
	piece.appliedScale = s
	local rig = piece.rig
	if rig.scale then
		rig.scale.Scale = s
	else
		local k = math.max(s, 0.02)
		for index, part in rig.parts do
			part.Size = rig.sizes[index] * k
		end
	end
end

local function queue(part: BasePart, frame: CFrame)
	moveParts[#moveParts + 1] = part
	moveFrames[#moveFrames + 1] = frame
end

-- Orientation, scale and the queued CFrame for one piece.
local function pose(piece, clock: number, dt: number)
	local rig = piece.rig
	local phase = piece.phase
	local kind = piece.kind
	local ease = 1 - math.exp(-SPIN_EASE * dt)
	local pos = piece.pos
	local scale = 1
	local age = clock - piece.t0
	if age < SPAWN_POP then
		scale = POP_FROM + (1 - POP_FROM) * backOut(age / SPAWN_POP)
	elseif piece.landAt then
		local sinceLand = clock - piece.landAt
		if sinceLand < LAND_PULSE then
			local u = sinceLand / LAND_PULSE
			scale *= 1 + 0.14 * math.sin(u * math.pi) * (1 - u)
		end
	end
	if phase == "seek" and piece.seekDur then
		local u = math.clamp((clock - piece.seekT0) / piece.seekDur, 0, 1)
		if u < 0.2 then
			scale *= 1 + SEEK_POP_SCALE * math.sin((u / 0.2) * math.pi)
		elseif u > SEEK_SHRINK_FROM then
			local s = (u - SEEK_SHRINK_FROM) / (1 - SEEK_SHRINK_FROM)
			scale *= math.max(0.05, 1 - s * s)
		end
	end
	local mode = if phase == "rest" then "rest" elseif phase == "burst" then "air" else "seek"

	if kind == "power" then
		piece.spinRate += (STAR_SPIN[mode] * piece.dir - piece.spinRate) * ease
		piece.spinDeg = (piece.spinDeg + piece.spinRate * dt) % 360
		if not reducedNow then
			if phase == "rest" then
				local since = clock - piece.restAt
				local settle = math.clamp(since / 0.2, 0, 1)
				pos += Vector3.new(0, STAR_BOB * settle * math.sin(since * STAR_BOB_RATE), 0)
			end
			if phase ~= "seek" or (piece.seekDur and (clock - piece.seekT0) / piece.seekDur < SEEK_SHRINK_FROM) then
				scale *= 1 + STAR_PULSE * math.sin(clock * STAR_PULSE_RATE + piece.seed)
			end
		end
		rig.spin.Rotation = piece.spinDeg
		queue(rig.parts[1], CFrame.new(pos))
	elseif kind == "orb" then
		pos += Vector3.new(0, 0.2 * math.sin(clock * 3), 0)
		queue(rig.parts[1], CFrame.new(pos) * CFrame.Angles(0, clock * 3, clock * 1.5))
	else
		local spin = if kind == "cash" then COIN_SPIN[mode] else COIN_SPIN[mode] * 0.6
		piece.yawRate += (spin * piece.dir - piece.yawRate) * ease
		piece.yaw += piece.yawRate * dt
		piece.roll += piece.rollRate * dt
		if not (phase == "burst" and piece.bounces == 0) then
			-- After the first contact the flip dies out and the coin settles to a slight lean.
			piece.rollRate *= math.exp(-8 * dt)
			local goal = math.round((piece.roll - COIN_TILT) / math.pi) * math.pi + COIN_TILT
			piece.roll += (goal - piece.roll) * (1 - math.exp(-COIN_SETTLE * dt))
		end
		if kind == "cash" and phase == "rest" and not reducedNow then
			local since = clock - piece.restAt
			local settle = math.clamp(since / 0.2, 0, 1)
			pos += Vector3.new(0, COIN_BOB * settle * math.sin(since * COIN_BOB_RATE + piece.seed), 0)
		end
		local frame = CFrame.new(pos) * CFrame.Angles(0, piece.yaw, 0) * CFrame.Angles(0, 0, piece.roll)
		if kind == "gem" then
			frame = CFrame.new(pos) * CFrame.Angles(piece.roll * 0.5, piece.yaw, piece.roll)
		end
		for _, part in rig.parts do
			queue(part, frame)
		end
		if rig.trailCarrier then
			queue(rig.trailCarrier, CFrame.new(pos))
		end
	end
	piece.shown = pos
	applyScale(piece, scale)
end

local function stepBurst(piece, clock: number, dt: number)
	local sdt = dt * BURST_TIME_SCALE
	local vel = piece.vel
	local drag = math.exp(-DRAG * sdt)
	local vx, vz = vel.X * drag, vel.Z * drag
	local vy = vel.Y - GRAVITY * sdt
	local pos = piece.pos + Vector3.new(vx, (vel.Y + vy) * 0.5, vz) * sdt
	local ground = piece.floor + piece.lift
	if pos.Y <= ground and vy < 0 then
		pos = Vector3.new(pos.X, ground, pos.Z)
		piece.bounces += 1
		if piece.bounces == 1 then
			piece.landAt = clock
		end
		if -vy * BOUNCE >= BOUNCE_MIN and piece.bounces <= MAX_BOUNCES then
			vy = -vy * BOUNCE
			vx *= GROUND_SLIDE
			vz *= GROUND_SLIDE
			piece.rollRate *= 0.45
		else
			vx, vy, vz = 0, 0, 0
			piece.phase = "rest"
			piece.restAt = clock
			if not piece.collectAt then
				piece.collectAt = math.min(clock + range(REST_TIME), piece.t0 + COLLECT_BY)
			end
		end
	end
	piece.pos = pos
	piece.vel = Vector3.new(vx, vy, vz)
end

-- Returns false when the piece was finished and released.
local function stepPiece(piece, clock: number, dt: number, target: Vector3?): boolean
	local phase = piece.phase
	local collectable = piece.kind ~= "orb"
	if phase == "burst" then
		stepBurst(piece, clock, dt)
	elseif phase == "rest" then
		if collectable and target and piece.collectAt and clock >= piece.collectAt then
			startSeek(piece, clock, target)
		end
	elseif phase == "seek" then
		if not target then
			finishPiece(piece, true)
			return false
		end
		local u = math.clamp((clock - piece.seekT0) / piece.seekDur, 0, 1)
		-- Smooth ease-in-out acceleration: gentle lift-off, crisp arrival, zero velocity kink.
		local t = u * u * (2.2 - 1.2 * u)
		local p0 = piece.seekP0
		local p1 = p0:Lerp(target, 0.38) + Vector3.new(0, piece.arcUp, 0) + piece.arcPerp * piece.arcSide
		local inv = 1 - t
		piece.pos = p0 * (inv * inv) + p1 * (2 * inv * t) + target * (t * t)
		if not piece.trailCut and u >= SEEK_TRAIL_CUT then
			piece.trailCut = true
			if piece.rig.trail then
				piece.rig.trail.Enabled = false
			end
		end
		if u >= 1 then
			settlePiece(piece, piece.kind == "gem")
			if piece.rig.trail and not reducedNow and (piece.kind == "cash" or piece.kind == "power") then
				hideRigBody(piece.rig)
				piece.phase = "fade"
				piece.fadeUntil = clock + TRAIL_FADE_HOLD
				return true
			end
			pool:Release(piece)
			return false
		end
	elseif phase == "fade" then
		-- Coin mesh is hidden while its trail ribbon finishes fading out smoothly.
		if clock >= (piece.fadeUntil or 0) then
			pool:Release(piece)
			return false
		end
		return true
	elseif phase == "hold" then
		-- Capacity orb (L5): spins in place until it expires.
		if clock >= piece.restUntil then
			pool:Release(piece)
			return false
		end
	end
	pose(piece, clock, dt)
	return true
end

-- ── Carry (L4) ─────────────────────────────────────────────────────────────────────────────────

local function carryNumbers()
	local carried = tonumber(player:GetAttribute("CarriedPacks")) or 0
	local reserved = tonumber(player:GetAttribute("ReservedPacks")) or 0
	local capacity = tonumber(player:GetAttribute("PackCapacity")) or 5
	return carried, reserved, capacity
end

local function loadTextures()
	if packTextures == nil then
		packTextures = false
		local ok, result = pcall(function()
			return require(script.Parent.Parent.ui.PackTextures)
		end)
		if ok and type(result) == "table" then
			packTextures = result
		end
	end
	return packTextures
end

-- Rarity colour of a pack key: claim packs map to a rarity (PackCatalog.ClaimPacks); others read
-- as Common.
local function packColor(key: string?): Color3
	for rarity, packKey in Catalog.ClaimPacks do
		if packKey == key then
			return Contract.RarityColors[rarity] or C.Hint
		end
	end
	return Contract.RarityColors.Common or C.Hint
end

local function packName(key: string?): string
	local pack = key and Catalog.Packs[key]
	return if pack then pack.name else tostring(key or "Mystery") .. " Pack"
end

local function cardFace(card: BasePart, face: Enum.NormalId, key: string?)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "CardFace" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = CARD_PPS
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.MaxDistance = CARD_MAX_DISTANCE
	gui.ClipsDescendants = false
	local aura = require(script.Parent.Parent.ui.PackAura)
	local art = Instance.new("ImageLabel")
	art.Name = "Art"
	art.BackgroundTransparency = 1
	art.AnchorPoint = Vector2.new(0.5, 0.5)
	art.Position = UDim2.fromScale(0.5, 0.5)
	art.Size = UDim2.fromScale(1, 1)
	local textures = loadTextures()
	if textures then
		local image, offset, size = textures.wrapper(key)
		art.Image = image
		art.ImageRectOffset = offset
		art.ImageRectSize = size
		local seal = Instance.new("ImageLabel")
		seal.Name = "Seal"
		seal.Size = UDim2.fromScale(1, 120 / 944)
		seal.BackgroundTransparency = 1
		seal.Image = aura.seal(key)
		seal.Parent = art
	end
	art.Parent = gui
	gui.Parent = card
	aura.watch(art, key, 2)
end

-- A pack card: a small transparent block carrying the wrapper art on both faces.
local function makeCard(key: string?): Part
	local card = Instance.new("Part")
	card.Name = "LootPackCard"
	card.Anchored = true
	card.CanCollide = false
	card.CanQuery = false
	card.CanTouch = false
	card.CastShadow = false
	card.Massless = true
	card.Transparency = 1
	card.Size = CARD_SIZE
	card:SetAttribute("PackKey", key)
	cardFace(card, Enum.NormalId.Front, key)
	cardFace(card, Enum.NormalId.Back, key)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, CARD_SIZE.Y * 0.35, 0)
	a0.Parent = card
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -CARD_SIZE.Y * 0.35, 0)
	a1.Parent = card
	local trail = Instance.new("Trail")
	trail.Name = "FlightTrail"
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.25
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1))
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.LightEmission = 1
	trail.FaceCamera = true
	trail.Enabled = false
	trail.Parent = card
	card.Parent = container()
	return card
end

local function addOrbitCard(part: Part)
	local trail = part:FindFirstChild("FlightTrail")
	if trail then
		trail.Enabled = false
	end
	part.Parent = container()
	-- Enter at the angle the card arrived from so it slides into its slot instead of jumping.
	local root = avatar()
	local offset = 0
	if root then
		local d = part.Position - root.Position
		offset = math.atan2(d.Z, d.X) - os.clock() * ORBIT_SPEED
	end
	table.insert(orbitCards, { part = part, offset = offset })
end

local function syncCarry()
	local carried = carryNumbers()
	local root = avatar()
	-- Attributes can arrive before the chest receipt. Replace any temporary
	-- stand-ins as soon as their actual cards start flying.
	local limit = if root and player:GetAttribute("RunId") then math.min(carried, MAX_ORBIT_CARDS) else 0
	local want = math.clamp(carried - backHolders, 0, limit)
	for i = #orbitCards, 1, -1 do
		if #orbitCards <= want then
			break
		end
		-- If the receipt leads the count, preserve earlier, already-revealed cards.
		if #orbitCards > limit or not orbitCards[i].part:GetAttribute("PackKey") then
			table.remove(orbitCards, i).part:Destroy()
		end
	end
	while #orbitCards < want do
		-- Packs that never came out of a chest here (rejoin, respawn, Studio credit) appear in place.
		local card = makeCard(nil)
		if root then
			card.CFrame = root.CFrame
		end
		addOrbitCard(card)
	end
end

local function slotFrame(root: BasePart, index: number, offset: number, clock: number): CFrame
	local theta = clock * ORBIT_SPEED + offset
	local out = Vector3.new(math.cos(theta), 0, math.sin(theta))
	local bob = ORBIT_BOB * math.sin(clock * 2.2 + index * 1.7)
	local pos = root.Position + Vector3.new(0, ORBIT_HEIGHT + bob, 0) + out * ORBIT_RADIUS
	-- Front face points out from the avatar, so a card at the side is seen edge-on (ref 06:09.6).
	return CFrame.lookAt(pos, pos + out) * CFrame.Angles(-ORBIT_TILT, 0, 0)
end

local function targetOffset(index: number, count: number): number
	return (index - 1) * 2 * math.pi / math.max(count, 1)
end

local function placeOrbit(clock: number, dt: number)
	local count = #orbitCards
	if count == 0 then
		return
	end
	local root = avatar()
	if not root then
		return
	end
	local k = math.clamp(dt * ORBIT_EASE, 0, 1)
	for index, slot in orbitCards do
		-- Ease the offset toward an even spacing, along the shorter way round.
		local goal = targetOffset(index, count)
		local diff = (goal - slot.offset + math.pi) % (2 * math.pi) - math.pi
		slot.offset += diff * k
		queue(slot.part, slotFrame(root, index, slot.offset, clock))
	end
end

-- Where a card arriving now should aim: the slot it will take.
local function arrivalFrame(clock: number): CFrame?
	local root = avatar()
	if not root then
		return nil
	end
	local count = #orbitCards + 1
	return slotFrame(root, count, targetOffset(count, count), clock)
end

-- ── Chest packs (L3, L4) ───────────────────────────────────────────────────────────────────────

local function stopShimmer(flow)
	if flow.shimmer then
		VfxTemplates.SetLooping(flow.shimmer, false, quality())
		flow.shimmer:Release()
		flow.shimmer = nil
	end
end

local function currentRun(flow)
	return flow.runId ~= nil and flow.runId == player:GetAttribute("RunId")
end

local function finishFlow(flow, landed: boolean)
	stopShimmer(flow)
	backHolders = math.max(0, backHolders - 1)
	flow.done = true
	if landed and currentRun(flow) and avatar() then
		addOrbitCard(flow.card)
		local root = avatar()
		task.delay(CARD_LABEL_DELAY, function()
			if root and root.Parent and avatar() == root and currentRun(flow) then
				Sound.Play("PackCarried")
				RewardHud.Pack(flow.tier)
				WorldText.Spawn("Pickup", root, { { text = "+" .. flow.name, color = flow.color } }, {
					offset = Vector3.new(0, 4.6, 0),
					rise = 0.9,
					life = CARD_LABEL_LIFE,
				})
			end
		end)
	else
		flow.card:Destroy()
	end
	syncCarry()
end

local function restFrame(flow, clock: number): CFrame
	local bob = 0.1 * math.sin(clock * 2.6 + flow.order)
	return CFrame.new(flow.land + Vector3.new(0, CARD_LIFT + bob, 0))
		* CFrame.Angles(0, flow.yaw + (clock - flow.restAt) * CARD_REST_SPIN, 0)
		* CFrame.Angles(-CARD_LEAN, 0, 0)
end

local function stepFlows(clock: number)
	for index = #flows, 1, -1 do
		local flow = flows[index]
		local card = flow.card
		if flow.phase == "wait" then
			if clock >= flow.tossAt then
				flow.phase = "toss"
				if avatar() and currentRun(flow) then
					Sound.Play("PackToss", { origin = flow.from })
				end
				-- Place it before parenting so the trail never streaks from the world origin.
				card.CFrame = CFrame.new(flow.from) * CFrame.Angles(0, flow.yaw, 0)
				card.Parent = container()
				local trail = card:FindFirstChild("FlightTrail")
				if trail and not reduced() then
					trail:Clear()
					trail.Enabled = true
				end
			end
		elseif flow.phase == "toss" then
			local a = math.clamp((clock - flow.tossAt) / CARD_TOSS, 0, 1)
			local rest = flow.land + Vector3.new(0, CARD_LIFT, 0)
			local pos = flow.from:Lerp(rest, a) + Vector3.yAxis * (CARD_TOSS_UP * 4 * a * (1 - a))
			local tumble = (1 - a) * math.pi * 1.5
			card.CFrame = CFrame.new(pos) * CFrame.Angles(0, flow.yaw, 0) * CFrame.Angles(-CARD_LEAN * a - tumble, 0, 0)
			if a >= 1 then
				flow.phase = "rest"
				flow.restAt = clock
				flow.seekAt = clock + CARD_REST + flow.order * CARD_STAGGER
				local trail = card:FindFirstChild("FlightTrail")
				if trail then
					trail.Enabled = false
				end
				flow.shimmer = playVfx("FB_Loot_PackShimmer", restFrame(flow, clock), { manual = true })
				if flow.shimmer then
					VfxTemplates.SetLooping(flow.shimmer, true, quality())
				end
			end
		elseif flow.phase == "rest" then
			local frame = restFrame(flow, clock)
			card.CFrame = frame
			if flow.shimmer then
				flow.shimmer:SetCFrame(frame)
			end
			if clock >= flow.seekAt then
				-- Auto pickup: no prompt, no reach; the server granted the pack at the open.
				stopShimmer(flow)
				local goal = arrivalFrame(clock)
				if not goal then
					finishFlow(flow, false)
				elseif (goal.Position - frame.Position).Magnitude > CARD_SNAP then
					finishFlow(flow, true)
				else
					flow.phase = "seek"
					flow.t0 = clock
					flow.p0 = frame
					local distance = (goal.Position - frame.Position).Magnitude
					flow.seekTime = math.clamp(distance / CARD_SEEK_SPEED, CARD_SEEK[1], CARD_SEEK[2])
					local trail = card:FindFirstChild("FlightTrail")
					if trail and not reduced() then
						trail:Clear()
						trail.Enabled = true
					end
				end
			end
		elseif flow.phase == "seek" then
			local goal = arrivalFrame(clock)
			if not goal then
				finishFlow(flow, false)
			else
				local a = math.clamp((clock - flow.t0) / flow.seekTime, 0, 1)
				local eased = a * a * (3 - 2 * a)
				local frame = flow.p0:Lerp(goal, eased) + Vector3.yAxis * (math.sin(a * math.pi) * 1.2)
				card.CFrame = frame
				if a >= 1 then
					finishFlow(flow, true)
				end
			end
		end
		if flow.done then
			table.remove(flows, index)
		end
	end
end

-- ── Frame loop ─────────────────────────────────────────────────────────────────────────────────

local function closeStream(rec)
	if rec.closed then
		return
	end
	rec.closed = true
	Store.ReleaseStream(rec.id)
	local index = table.find(streams, rec)
	if index then
		table.remove(streams, index)
	end
end

local function abortKills()
	-- The avatar died or is gone: nothing can collect the loot, so settle the wallet now.
	counts.aborted += 1
	for _, piece in pool and pool:Live() or {} do
		if piece.rec then
			piece.rec = nil
			pool:Release(piece)
		end
	end
	for _, rec in table.clone(streams) do
		closeStream(rec)
	end
end

local function onFrame(dt: number)
	dt = math.clamp(dt, 0, MAX_DT)
	local clock = os.clock()
	local root = avatar()
	if #streams > 0 then
		if not root then
			abortKills()
		else
			for _, rec in table.clone(streams) do
				if clock - rec.t0 >= Store.HoldMax then
					showPayout(rec)
					closeStream(rec)
				end
			end
		end
	end
	if pool and pool:Count() > 0 then
		reducedNow = reduced()
		local target = if root then root.Position + TARGET_OFFSET else nil
		for _, piece in pool:Live() do
			if piece.phase and piece.rig then
				stepPiece(piece, clock, dt, target)
			end
		end
	end
	placeOrbit(clock, dt)
	if #moveParts > 0 then
		pcall(workspace.BulkMoveTo, workspace, moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moveParts)
		table.clear(moveFrames)
	end
	stepFlows(clock)
end

local function start()
	if started then
		return
	end
	started = true
	-- Heartbeat, after physics: pieces and orbiting cards follow the avatar's simulated position,
	-- and the loop keeps time even while a window is not drawing.
	RunService.Heartbeat:Connect(onFrame)
	for _, name in { "CarriedPacks", "ReservedPacks", "PackCapacity", "BagFull" } do
		player:GetAttributeChangedSignal(name):Connect(syncCarry)
	end
	player.CharacterAdded:Connect(function()
		task.defer(syncCarry)
	end)
	syncCarry()
end

-- ── Presenters ─────────────────────────────────────────────────────────────────────────────────

local function pieceCount(receipt): number
	if reduced() then
		return REDUCED_PIECES
	end
	local total = (tonumber(receipt.cash) or 0) + (tonumber(receipt.power) or 0)
	local count = MIN_PIECES + math.floor(3 * math.log(1 + total / 40, 2))
	if receipt.guardian then
		count += 4
	end
	return math.clamp(count, MIN_PIECES, MAX_PIECES)
end

local function shuffle(list)
	for index = #list, 2, -1 do
		local other = random:NextInteger(1, index)
		list[index], list[other] = list[other], list[index]
	end
	return list
end

local function presentKill(receipt)
	counts.kills += 1
	local cash = math.max(0, tonumber(receipt.cash) or 0)
	local power = math.max(0, tonumber(receipt.power) or 0)
	local root = avatar()
	local origin = receipt.origin or (root and root.Position)
	if not (root and origin) or (cash <= 0 and power <= 0) then
		Store.ReleaseStream(receipt.id)
		return
	end
	reducedNow = reduced()
	local count = pieceCount(receipt)
	local nCash, nPower = 0, 0
	if cash > 0 and power > 0 then
		nPower = math.clamp(math.floor(count * POWER_SHARE + 0.5), 1, count - 1)
		nCash = count - nPower
	elseif cash > 0 then
		nCash = count
	else
		nPower = count
	end
	refreshRayFilter()
	local floor = groundY(origin)
	local rec = { t0 = os.clock(), pending = nCash + nPower, closed = false, receipt = receipt, id = receipt.id }
	table.insert(streams, rec)
	playVfx("FB_Loot_LootSpark", CFrame.new(origin.X, floor, origin.Z))
	local kinds = {}
	for _ = 1, nCash do
		table.insert(kinds, "cash")
	end
	for _ = 1, nPower do
		table.insert(kinds, "power")
	end
	shuffle(kinds)
	-- Even angular slots with jitter give a loose ring rather than a clump.
	local base = random:NextNumber(0, math.pi * 2)
	for index, kind in kinds do
		local angle = base + (index - 1 + random:NextNumber(-0.4, 0.4)) / count * math.pi * 2
		local jitter = Vector3.new(random:NextNumber(-1, 1), 0, random:NextNumber(-1, 1)) * SPAWN_JITTER
		local from = Vector3.new(origin.X, floor + SPAWN_HEIGHT, origin.Z) + jitter
		local value = if kind == "cash" then cash / nCash else power / nPower
		spawnBurst(kind, from, angle, range(LAUNCH_REACH), range(LAUNCH_UP), floor, rec, value)
	end
end

-- A new drop replaces only this court's sequence. Opening is authoritative, even on a full bag.
local chestSounds = {}
local held = 0 -- packs the tower chest has yet to hand over
local function clearChests()
	for _, stop in chestSounds do
		stop()
	end
	table.clear(chestSounds)
end
player.CharacterRemoving:Connect(clearChests)
player:GetAttributeChangedSignal("RunId"):Connect(function()
	-- Banking or death may precede the toss, shimmer or final seek. Retire
	-- obsolete cards together before reconciling the new run's orbit.
	for index = #flows, 1, -1 do
		local flow = flows[index]
		if not currentRun(flow) then
			stopShimmer(flow)
			flow.card:Destroy()
			table.remove(flows, index)
		end
	end
	backHolders, held = #flows, 0
	syncCarry()
	if not player:GetAttribute("RunId") then
		clearChests()
	end
end)

local function presentChestReady(receipt)
	counts.chestReady += 1
	-- The tower's own chest presents its award. Its packs join the orbit when they reach the counter.
	if BossChest.Ready(receipt) then
		held = #(receipt.wrappers or {})
		backHolders += held
		syncCarry()
		return
	end
	local origin = receipt.origin
	if typeof(origin) ~= "Vector3" then
		return
	end
	local zone = receipt.zoneKey or "local"
	if chestSounds[zone] then
		chestSounds[zone]()
	end
	chestSounds[zone] = Sound.PlayLayers({
		{ cue = "ChestDrop", at = CHEST_DELAY, origin = origin },
		{ cue = "ChestRattle", at = CHEST_DELAY + 0.6, origin = origin },
	})
	task.delay(CHEST_DELAY, function()
		refreshRayFilter()
		playVfx("FB_Loot_ChestBeam", CFrame.new(origin.X, groundY(origin), origin.Z))
	end)
end

local function spawnOrb(origin: Vector3)
	counts.orbs += 1
	refreshRayFilter()
	local floor = groundY(origin)
	local piece = ensurePool():Acquire()
	activate(piece, "orb")
	piece.kind = "orb"
	piece.phase = "hold"
	piece.t0 = os.clock() - SPAWN_POP
	piece.pos = Vector3.new(origin.X, floor + LIFT.orb, origin.Z)
	piece.restUntil = os.clock() + ORB_LIFE
	piece.value = 0
end

-- Reconcile the orbiting cards with the packs that were kept, including old ties.
local function settleOrbit(receipt)
	for i = #orbitCards, 1, -1 do
		local old = orbitCards[i]
		if receipt.haul[i] and old.part:GetAttribute("PackKey") ~= receipt.haul[i] then
			local part = makeCard(receipt.haul[i])
			part.CFrame = old.part.CFrame
			old.part:Destroy()
			old.part = part
		end
	end
	local root = avatar()
	for i = #orbitCards + 1, math.min(MAX_ORBIT_CARDS, #receipt.haul) do
		local part = makeCard(receipt.haul[i])
		part.CFrame = CFrame.new((if root then root.Position else receipt.origin) + Vector3.new(0, 3, 0))
		addOrbitCard(part)
	end
end

local function presentChestOpened(receipt)
	-- EncounterRewards prefixes both open and full receipts with the run ID.
	local runId = player:GetAttribute("RunId")
	local sourceRun = string.match(receipt.id or "", "^([^:]+):open:") or string.match(receipt.id or "", "^([^:]+):full:")
	if sourceRun and sourceRun ~= runId then
		return
	end
	counts.chestOpened += 1
	local root = avatar()
	local origin = receipt.origin
	if typeof(origin) ~= "Vector3" then
		origin = root and (root.Position + root.CFrame.LookVector * 6)
	end
	if typeof(origin) ~= "Vector3" then
		return
	end
	local wrappers = receipt.wrappers or {}
	if receipt.award then
		require(script.Parent.Toasts).Award(receipt)
	end
	if BossChest.Opened(receipt, function()
		if player:GetAttribute("RunId") == runId then
			backHolders = math.max(0, backHolders - held)
			held = 0
			settleOrbit(receipt)
		end
	end) then
		if #wrappers == 0 and player:GetAttribute("BagFull") == true then
			refreshRayFilter()
			spawnOrb(origin)
		end
		return
	end
	refreshRayFilter()
	local floor = groundY(origin)
	local ground = Vector3.new(origin.X, floor, origin.Z)
	-- The chest opens itself with a second sky beam over it (A 02:44.2, Fresh 21:32.3) and the spill,
	-- full bag included (Fresh 21:32.4 at 5/5).
	playVfx("FB_Loot_ChestBeam", CFrame.new(ground))
	playVfx("FB_Loot_ChestOpen", CFrame.new(ground))
	-- Fresh 21:01 and 34:32: this is the guardian coffer spilling its rewards.
	playVfx("FB_Loot_ChestBurst", CFrame.new(ground))
	local zone = receipt.zoneKey or "local"
	if chestSounds[zone] then
		chestSounds[zone]()
	end
	chestSounds[zone] = Sound.PlayLayers({
		{ cue = "ChestIgnition", origin = ground },
		{ cue = "ChestReveal", at = 0.09, origin = ground },
	})
	-- Gem spill: presentation only, it carries no grant.
	local gems = if reduced() then GEM_REDUCED else random:NextInteger(GEM_COUNT[1], GEM_COUNT[2])
	local from = ground + Vector3.new(0, 1, 0)
	local clock = os.clock()
	for _ = 1, gems do
		local piece =
			spawnBurst("gem", from, random:NextNumber(0, math.pi * 2), range(GEM_REACH), range(GEM_UP), floor, nil, 0)
		piece.collectAt = clock + range(GEM_STREAM_AT)
	end
	if receipt.haul and receipt.award then
		settleOrbit(receipt)
		return
	end
	if #wrappers == 0 then
		-- L5: nothing new fits. The uncollectable pack stays on the ground as a spinning orb.
		if player:GetAttribute("BagFull") == true then
			spawnOrb(origin)
		end
		return
	end
	-- Pack cards: one per wrapper, tossed onto the ground beside the chest toward the avatar's side,
	-- then picked up automatically (stepFlows).
	local toward = if root then Vector3.new(root.Position.X - ground.X, 0, root.Position.Z - ground.Z) else Vector3.zero
	local base = if toward.Magnitude > 0.1 then math.atan2(toward.Z, toward.X) else random:NextNumber(0, math.pi * 2)
	local total = #wrappers
	for order, tier in wrappers do
		local angle = base + (order - (total + 1) / 2) * 0.6 + random:NextNumber(-0.5, 0.5)
		local reach = range(CARD_REACH)
		local spot = ground + Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach
		local card = makeCard(tier)
		card.Parent = nil
		table.insert(flows, {
			phase = "wait",
			card = card,
			tier = tier,
			name = packName(tier),
			color = packColor(tier),
			order = order - 1,
			from = ground + Vector3.new(0, 3, 0),
			land = Vector3.new(spot.X, groundY(spot, floor), spot.Z),
			yaw = angle + math.pi / 2 + random:NextNumber(-0.3, 0.3),
			runId = runId,
			tossAt = clock + (order - 1) * CARD_STAGGER,
		})
		backHolders += 1
	end
	syncCarry()
end

function Loot.Present(receipt)
	start()
	local kind = receipt.kind
	if kind == "KillReward" then
		presentKill(receipt)
	elseif kind == "ChestReady" then
		presentChestReady(receipt)
	elseif kind == "ChestOpened" then
		presentChestOpened(receipt)
	end
end

function Loot.DebugState()
	local live, kinds, phases = 0, {}, {}
	if pool then
		for _, piece in pool:Live() do
			live += 1
			kinds[piece.kind or "?"] = (kinds[piece.kind or "?"] or 0) + 1
			phases[piece.phase or "?"] = (phases[piece.phase or "?"] or 0) + 1
		end
	end
	local carried, reserved, capacity = carryNumbers()
	return {
		pieces = live,
		kinds = kinds,
		phases = phases,
		starArt = if starContent and starImage then "editable" elseif starContent == false then "frames" else "unbuilt",
		pool = if pool then pool:Stats() else nil,
		streams = #streams,
		flows = #flows,
		orbitCards = #orbitCards,
		backHolders = backHolders,
		carry = { carried = carried, reserved = reserved, capacity = capacity, text = if carried > 0 then ("%d/%d"):format(carried, capacity) else "" },
		chestDelay = CHEST_DELAY,
		counts = table.clone(counts),
		store = Store.State(),
	}
end

start()

return Loot
