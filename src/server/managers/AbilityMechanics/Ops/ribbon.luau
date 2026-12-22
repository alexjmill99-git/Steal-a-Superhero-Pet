--!nonstrict
-- Hook op "ribbon" (L15 Sunstreak, "Ribbons"; batch 5, approved by the batch 5 lead 2 Dec 17:50). Module shape:
-- package 2's Ops loader (batch-4\assign\P2-ops-loader.md, coordinator ruling #3751); this file adds no line to init.
-- Exact semantics: D:\Roblox\SuperheroPets\ability\L15\ops-ribbon-proposal.md. Numbers are proposals (L15 batch 5).
--
-- Kit line: "It runs on ribbons of light it lays in the air. Ribbons stay for 5 s and it moves at double speed on them."
--   { op = "ribbon", at = "chord" | "lane" | "star", count = 1, offset = 0, length?, reach = 0.6, width = 6,
--     height = 8, lifetime = 5, share = 0.08, part = n? }
-- accept: for every part (or MULTI part `part`) the ribbon segments are computed from its placed footprint:
--   "chord" = `count` segments `length` long across the shape at `reach` x its radius (lane: reach x its length),
--   perpendicular to the cast direction, spaced `offset` apart along it; "lane" = `count` segments along the lane
--   spine, full length, spread sideways over +/- `offset`; "star" = `count` rays from the footprint centre, `reach` x
--   its radius long, evenly spaced from the cast direction. Endpoints are floor-snapped; the ribbon is drawn `height`
--   above the floor (visual). Each ribbon's cut footprint is a lane `width` wide along its segment. Published on
--   CastAccepted as abilityKit.hook.ribbon = { lifetime, height, speed, ribbons = { { part, a, b, width, height, key } },
--   footprints = { Tokens.Describe(lane) per ribbon } } (H4: the gate sees every lane a ribbon cuts).
-- part: at that part's contact each planned ribbon of the part is planted (Hooks.Plant kind "Ribbon", lifetime L + 0.25,
--   tick = L), with the cast's zone and enemy generations. One CastPulse beat = "ribbon" with { id, key, a, b, width,
--   height, plantedAt, expiresAt = plantedAt + L } tells clients the exact laying time.
-- tick "Ribbon" (once, at plantedAt + L): the cut as it fades. Every enemy of the ribbon's zone inside its lane takes
--   cast.unit x share (no target or hit cap; overlapping ribbons each strike). CastPulse beat = "ribbonCut" with the
--   hits. When the caster has left the ribbon's zone it strikes nothing and expires.
-- Live budget (lead condition, not a hit cap): at most MAX_LIVE ribbons per caster (casterKey); planting past it cuts the
--   oldest at once (its damage is not lost) and expires it.
-- Double speed: one module sampler (Heartbeat, 10 Hz). While the owner's avatar root is within BAND studs (horizontal)
--   of the spine of any live ribbon laid by that owner's L15 casts (manual or pet) in the avatar's current zone, the
--   op sets PetRoleManager.SetSpeedFactor(player, "L15Ribbon", 2) (batch 5 hunk, lead 2 Dec 17:50); on leaving the
--   band, death, a zone change or the last ribbon fading it sets nil. Player attribute RibbonRun = true while boosted
--   (clients draw the foot streak). The op never writes WalkSpeed itself.
-- Inert unless a row names the op: no sampler, no plant, no init edit, no tail, no taken.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local IS_STUDIO = RunService:IsStudio()
local KIND = "Ribbon"
local MAX_LIVE = 40 -- per caster (lead-accepted live budget; oldest cuts early)
local BAND = 5 -- studs: horizontal distance from a ribbon's spine that counts as "on" it
local SPEED = 2 -- kit: double speed on ribbons
local FACTOR_KEY = "L15Ribbon"
local PERIOD = 0.1 -- sampler period (10 Hz)
local UP = Vector3.yAxis

local M = { name = "ribbon", MAX_LIVE = MAX_LIVE, BAND = BAND, SPEED = SPEED }
M.stats = { planted = 0, cuts = 0, cutHits = 0, earlyCuts = 0, zoneSkips = 0, boosts = 0, unboosts = 0, ticks = 0,
	micros = 0, maxMicros = 0, maxLive = 0, samples = 0 }

local opCtx = nil -- captured at the first accept (ctx is built once by init)
local byPlayer = {} -- player -> { ribbons = { object }, boosted = bool }
local connection = nil
local acc = 0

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

-- Horizontal distance from p to the segment a-b.
local function segmentDistance(p, a, b)
	local pa, ba = flat(p - a), flat(b - a)
	local len2 = ba:Dot(ba)
	local t = if len2 > 1e-6 then math.clamp(pa:Dot(ba) / len2, 0, 1) else 0
	return (pa - ba * t).Magnitude
end

-- The ribbon segments (pairs of points) of one placed part footprint.
local function segmentsOf(op, fp)
	local out = {}
	local dir = unitFlat(fp.direction or -Vector3.zAxis)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local at = op.at or "chord"
	local count = math.max(1, op.count or 1)
	local reach = op.reach or 0.6
	local centre = fp.origin
	if at == "lane" then
		local length = fp.length or ((fp.radius or 16) * 2)
		local start = fp.origin
		if fp.kind ~= "lane" and fp.kind ~= "path" then
			start = fp.origin - dir * (length * 0.5)
		end
		local offset = op.offset or 0
		for i = 1, count do
			local o = if count == 1 then 0 else offset * (2 * (i - 1) / (count - 1) - 1)
			table.insert(out, { start + side * o, start + side * o + dir * length })
		end
	elseif at == "star" then
		local length = (fp.radius or (fp.length and fp.length * 0.5) or 16) * reach
		for i = 0, count - 1 do
			local a = i * 2 * math.pi / count
			local ray = dir * math.cos(a) + side * math.sin(a)
			table.insert(out, { centre + ray * 1.5, centre + ray * length })
		end
	else -- "chord"
		local depth = if fp.kind == "lane" or fp.kind == "path" then (fp.length or 50) * reach else (fp.radius or 24) * reach
		local length = op.length or 10
		local offset = op.offset or 0
		for i = 1, count do
			local o = if count == 1 then 0 else offset * (2 * (i - 1) / (count - 1) - 1)
			local mid = centre + dir * (depth + o)
			table.insert(out, { mid - side * (length * 0.5), mid + side * (length * 0.5) })
		end
	end
	return out
end

local function partsOf(cast, op)
	local list = {}
	for _, part in cast.parts or {} do
		if (op.part == nil or op.part == part.index) and part.footprint then
			table.insert(list, part)
		end
	end
	return list
end

local function recordFor(player)
	local rec = byPlayer[player]
	if not rec then
		rec = { ribbons = {}, boosted = false }
		byPlayer[player] = rec
	end
	return rec
end

-- ── The cut ─────────────────────────────────────────────────────────────────────────────────────
local function cut(ctx, object, now, early)
	if object.cut then
		return
	end
	object.cut = true
	local t0 = os.clock()
	local cast = object.cast
	local zone = ctx.ZoneOf(cast.owner)
	if zone ~= nil and zone ~= object.zone then
		M.stats.zoneSkips += 1
		object.expiresAt = now -- the caster left this ribbon's zone: it strikes nothing
		return
	end
	local tickCast = {
		info = cast.info,
		owner = cast.owner,
		fromPet = cast.fromPet,
		target = nil,
		serial = cast.serial,
		origin = object.a,
		beat = "ribbonCut",
		releaseAt = object.plantedAt,
		damage = object.unitDamage,
		generations = object.generations,
		applications = {},
		criticals = ctx.NO_CRIT,
	}
	local hits = {}
	local params = ctx.SolidParams()
	for _, hit in ctx.Footprints.Query(object.footprint, ctx.Enemies.Candidates(cast.owner, object.zone, object.generations), params) do
		local result = ctx.host.apply(tickCast, now, hit.enemy, hit.point)
		if result then
			result.ribbon = true
			table.insert(hits, result)
		end
	end
	M.stats.cuts += 1
	M.stats.cutHits += #hits
	if early then
		M.stats.earlyCuts += 1
	end
	ctx.send(cast, "CastPulse", {
		castId = cast.info.castId,
		action = cast.info.action,
		ownerId = cast.info.ownerId,
		kit = cast.info.kit,
		kitId = cast.kitId or "L15",
		point = (object.a + object.b) * 0.5,
		impactAt = now,
		targets = hits,
		beat = "ribbonCut",
		ribbonId = object.id,
		early = early or nil,
		migrated = true,
	})
	if ctx.isStudio then
		ctx.record(ctx.studioLog, { kind = "RibbonCut", castId = cast.info.castId, ribbon = object.id, at = now, early = early,
			hits = ctx.summarizeHits(hits) }, 400)
	end
	local micros = (os.clock() - t0) * 1e6
	M.stats.ticks += 1
	M.stats.micros += micros
	M.stats.maxMicros = math.max(M.stats.maxMicros, micros)
end

-- ── Double speed on live ribbons ─────────────────────────────────────────────────────────────────
local function setBoost(player, rec, on)
	if rec.boosted == on then
		return
	end
	rec.boosted = on
	local roles = opCtx and opCtx.PetRoles
	if roles and roles.SetSpeedFactor then
		pcall(roles.SetSpeedFactor, player, FACTOR_KEY, if on then SPEED else nil)
	end
	if player.Parent then
		player:SetAttribute("RibbonRun", if on then true else nil)
	end
	if on then
		M.stats.boosts += 1
	else
		M.stats.unboosts += 1
	end
end

local function sample(now)
	local t0 = os.clock()
	M.stats.samples += 1
	local any = false
	for player, rec in byPlayer do
		for i = #rec.ribbons, 1, -1 do
			local object = rec.ribbons[i]
			if object.cut or now >= object.plantedAt + object.life then
				table.remove(rec.ribbons, i)
			end
		end
		if not player.Parent then
			byPlayer[player] = nil
			continue
		end
		local on = false
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and humanoid and humanoid.Health > 0 and #rec.ribbons > 0 then
			local zone = opCtx and opCtx.ZoneOf(player)
			for _, object in rec.ribbons do
				if (zone == nil or zone == object.zone) and segmentDistance(root.Position, object.a, object.b) <= BAND then
					on = true
					break
				end
			end
		end
		setBoost(player, rec, on)
		if #rec.ribbons == 0 and not rec.boosted then
			byPlayer[player] = nil
		else
			any = true
		end
	end
	if not any and connection then
		connection:Disconnect()
		connection = nil
	end
	if IS_STUDIO and M.stats.samples % 20 == 0 then
		local s = M.stats
		Workspace:SetAttribute("RibbonOpStats", string.format(
			"planted=%d cuts=%d early=%d hits=%d zoneSkips=%d boosts=%d unboosts=%d avgCutUs=%.1f maxCutUs=%.1f maxLive=%d sampleUs=%.1f",
			s.planted, s.cuts, s.earlyCuts, s.cutHits, s.zoneSkips, s.boosts, s.unboosts, if s.ticks > 0 then s.micros / s.ticks else 0,
			s.maxMicros, s.maxLive, (os.clock() - t0) * 1e6))
	end
end

local function ensureSampler()
	if connection then
		return
	end
	acc = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < PERIOD then
			return
		end
		acc = 0
		local ok, err = pcall(sample, Workspace:GetServerTimeNow())
		if not ok then
			M.stats.lastError = tostring(err)
		end
	end)
end

-- ── Seams ───────────────────────────────────────────────────────────────────────────────────────
function M.accept(ctx, cast, op, _now, _tailUntil)
	opCtx = opCtx or ctx
	local params = ctx.SolidParams()
	local plan = cast.ribbonPlan or {}
	cast.ribbonPlan = plan
	local lifetime = math.clamp(op.lifetime or 5, 1, 8)
	local published = (cast.hook and cast.hook.ribbon and cast.hook.ribbon.ribbons) and cast.hook.ribbon or {
		lifetime = lifetime,
		height = op.height or 8,
		speed = SPEED,
		band = BAND,
		ribbons = {},
		footprints = {},
	}
	for _, part in partsOf(cast, op) do
		for _, seg in segmentsOf(op, part.footprint) do
			local a = ctx.Floor(seg[1] + UP * 3, params) or Vector3.new(seg[1].X, part.footprint.origin.Y, seg[1].Z)
			local b = ctx.Floor(seg[2] + UP * 3, params) or Vector3.new(seg[2].X, part.footprint.origin.Y, seg[2].Z)
			local span = flat(b - a)
			if span.Magnitude < 0.5 then
				continue
			end
			local lane = ctx.Tokens.Place({ token = "L-S" }, { caster = a }, span.Unit)
			lane.width = op.width or 6
			lane.length = span.Magnitude
			local key = #published.ribbons + 1
			local height = op.height or 8
			table.insert(plan, { part = part.index, a = a, b = b, width = lane.width, height = height, key = key, op = op,
				footprint = lane, lifetime = lifetime })
			table.insert(published.ribbons, { part = part.index, a = a, b = b, width = lane.width, height = height, key = key })
			table.insert(published.footprints, ctx.Tokens.Describe(lane))
		end
	end
	if #published.ribbons > 0 then
		ctx.setHook(cast, "ribbon", published) -- rides to clients as abilityKit.hook.ribbon
	end
	return nil
end

function M.part(ctx, cast, part, op, _partResults, now, _params)
	opCtx = opCtx or ctx
	local plan = cast.ribbonPlan
	if not plan then
		return false
	end
	local owner = cast.owner
	if not owner then
		return false
	end
	local rec = recordFor(owner)
	local generations = {}
	for _, enemy in ctx.Enemies.Candidates(cast.owner, cast.info.zone) do
		generations[enemy.id] = enemy.generation
	end
	local laid = {}
	for _, entry in plan do
		if entry.part == part.index and entry.op == op and not entry.object then
			local object = ctx.Hooks.Plant(cast.hooks, {
				kind = KIND,
				a = entry.a,
				b = entry.b,
				position = (entry.a + entry.b) * 0.5,
				footprint = entry.footprint,
				width = entry.width,
				lifetime = entry.lifetime + 0.25, -- the cut tick lands at plantedAt + life, inside the object's life
				tick = entry.lifetime,
				life = entry.lifetime,
				unitDamage = cast.unit * (op.share or 0.08),
				cast = cast,
				casterKey = cast.casterKey,
				generations = generations,
				zone = cast.info.zone,
				castId = cast.info.castId,
				key = entry.key,
			}, now)
			entry.object = object
			table.insert(rec.ribbons, object)
			M.stats.planted += 1
			table.insert(laid, { id = object.id, key = entry.key, a = entry.a, b = entry.b, width = entry.width,
				height = entry.height, plantedAt = now, expiresAt = now + entry.lifetime })
		end
	end
	-- Live budget per caster (not a hit cap): the oldest live ribbons cut at once.
	local mine = {}
	for _, object in rec.ribbons do
		if object.casterKey == cast.casterKey and not object.cut and now < object.plantedAt + object.life then
			table.insert(mine, object)
		end
	end
	M.stats.maxLive = math.max(M.stats.maxLive, #mine)
	local over = #mine - MAX_LIVE
	for i = 1, math.max(0, over) do
		local oldest = mine[i]
		cut(ctx, oldest, now, true)
		oldest.expiresAt = now
		ctx.Hooks.Remove(cast.hooks, oldest)
	end
	if #laid > 0 then
		ensureSampler()
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "ribbon", part = part.index, laid = #laid, live = #mine, early = math.max(0, over) })
		ctx.send(cast, "CastPulse", {
			castId = cast.info.castId,
			action = cast.info.action,
			ownerId = cast.info.ownerId,
			kit = cast.info.kit,
			kitId = cast.kitId or "L15",
			point = part.footprint.origin,
			impactAt = now,
			targets = {},
			beat = "ribbon",
			ribbons = laid,
			migrated = true,
		})
	end
	return false -- no counter changed
end

M.tick = {
	[KIND] = function(ctx, _state, object, at)
		cut(ctx, object, math.max(at, Workspace:GetServerTimeNow()), false)
	end,
}

-- Studio: live ribbons and boosts (gate reports and the A/B ledger).
function M.Debug()
	local out = {}
	for player, rec in byPlayer do
		out[player.Name] = { live = #rec.ribbons, boosted = rec.boosted }
	end
	return { stats = M.stats, players = out, sampler = connection ~= nil, count = #Players:GetPlayers() }
end

return M
