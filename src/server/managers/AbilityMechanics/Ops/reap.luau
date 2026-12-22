--!nonstrict
-- Hook op "reap" (L07 Reapjack, "Sow and reap"; batch 5 registry row `reap`, owner L07, approved by the batch 5 lead
-- 2 Dec 17:50 with conditions 1-5). Numbers are proposals: L07 batch 5.
--
-- Kit line: "Its hits sow grain on the floor that grows for 5 s. Its kicks reap grown grain as extra blades."
-- Sowing is the baseline op { op = "plant", kind = "Grain", at = "hits", lifetime = 7, radius = 7 } (init, unchanged).
-- Reaping:
--   { op = "reap", planted = "Grain", scope = "footprint" | "all", ripe = 1.0, grown = 5, from = 0.3, to = 1.0,
--     damage = 0.5, radius = 7, part = n? }
-- accept: the caster's live `planted` objects (cast.hooks) planted in the cast's zone that are ripe at contactAt
--   (age >= ripe) and, for scope "footprint", lie inside a placed part footprint (or within `radius` of one: a blade
--   standing at the rim still swings in). Published as abilityKit.hook.reap = { grown, from, to, ripe, grains = { { id,
--   position, radius, plantedAt } }, footprints = { Tokens.Describe(disc) per grain } } (H4: the gate sees every blade).
--   Studio fixture: Workspace attribute ReapFixture = n first plants n fully grown grains in the cast's zone (scope
--   "footprint": evenly along the first part's spine at half reach, a fan's arc at 0.6 of its radius; scope "all": a ring
--   at half the disc radius), so every reap cast reaps a pinned ripe field (DPM per slot, lead condition 4).
-- part (the first damaging part, or MULTI part `part`): the filter runs again at `now`. Every grain found is removed. A
--   grain planted in another zone is removed without damage (a skipped ground Mark). Otherwise a blade strikes a D-S
--   disc of `radius` at the grain: every enemy of the caster's zone inside takes cast.unit * damage * g, where
--   g = from + (to - from) * clamp(age / grown, 0, 1) (older grain, longer blade). No hit or target cap: an enemy among
--   three grains takes three blades. Blade results are tagged detonated = true, so `plant at="hits"` never sows from
--   them (lead condition 3: no runaway; grain is bounded by the casts' own hits).
--   Events: one ground Mark CastVerb with a target per grain { phase = "detonate", ground = true, radius, echo = id,
--   skipped? } (clients clear the grain and its sigil), per enemy hit { phase = "detonate", reap = id, damage }, and one
--   CastPulse beat = "reap", reaped = { { id, position, growth, skipped? } } with the hits as targets.
-- Inert unless a row names the op: no init edit, no tick, no tail, no taken.

local Workspace = game:GetService("Workspace")

local function unitFlat(v, fallback)
	local f = Vector3.new(v.X, 0, v.Z)
	if f.Magnitude > 1e-4 then
		return f.Unit
	end
	return fallback or -Vector3.zAxis
end

local function growthOf(op, object, now)
	local grown = math.max(0.1, op.grown or 5)
	local from, to = op.from or 0.3, op.to or 1.0
	local age = math.clamp((now - object.plantedAt) / grown, 0, 1)
	return from + (to - from) * age, now - object.plantedAt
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

-- Inside a placed footprint, or within `pad` of its outline (Tokens.Contains pads the shape).
local function near(ctx, fp, position, pad)
	return ctx.Tokens.Contains(fp, position, pad)
end

-- The grains this op reaps at `now`.
local function select(ctx, cast, op, now)
	local list = {}
	local ripe = op.ripe or 1.0
	local scope = op.scope or "footprint"
	local pad = op.radius or 7
	local parts = partsOf(cast, op)
	for _, object in ctx.Hooks.Planted(cast.hooks, op.planted or "Grain", now) do
		if now - object.plantedAt + 1e-6 < ripe then
			continue
		end
		if scope == "all" then
			table.insert(list, object)
		else
			for _, part in parts do
				if near(ctx, part.footprint, object.position, pad) then
					table.insert(list, object)
					break
				end
			end
		end
	end
	return list
end

-- Studio fixture (ReapFixture = n): n fully grown grains in the cast's zone, placed where this op reaps.
local function fixture(ctx, cast, op, now, tailUntil)
	if not ctx.isStudio then
		return
	end
	local n = Workspace:GetAttribute("ReapFixture")
	if type(n) ~= "number" or n < 1 then
		return
	end
	local part = partsOf(cast, op)[1]
	if not part then
		return
	end
	local fp = part.footprint
	local dir = unitFlat(fp.direction or cast.direction or -Vector3.zAxis)
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local points = {}
	n = math.floor(n)
	if (op.scope or "footprint") == "all" or fp.kind == "disc" or fp.kind == "ring" then
		local r = (fp.radius or fp.outer or 16) * 0.5
		for i = 0, n - 1 do
			local a = i * 2 * math.pi / n
			table.insert(points, fp.origin + (dir * math.cos(a) + side * math.sin(a)) * r)
		end
	elseif fp.kind == "fan" then
		local radius = (fp.radius or 24) * 0.6
		local arc = math.rad((fp.angle or 120) * 0.7)
		for i = 1, n do
			local a = if n == 1 then 0 else -arc / 2 + arc * (i - 1) / (n - 1)
			table.insert(points, fp.origin + (dir * math.cos(a) + side * math.sin(a)) * radius)
		end
	else
		local length = fp.length or 30
		for i = 1, n do
			table.insert(points, fp.origin + dir * (length * 0.5 * (i - 0.5) / n + length * 0.25))
		end
	end
	local params = ctx.SolidParams()
	local grown = op.grown or 5
	local targets = {}
	for _, point in points do
		local floor = ctx.Floor(point + ctx.UP * 3, params) or Vector3.new(point.X, fp.origin.Y, point.Z)
		local object = ctx.Hooks.Plant(cast.hooks, { kind = op.planted or "Grain", position = floor, radius = op.radius or 7,
			lifetime = grown + 2, castId = cast.info.castId, zone = cast.info.zone, fixture = true }, now - grown)
		-- live through the cast's tail (Studio: now + 2 expired before the Q's contact 2.75 s after acceptance, Q reaped 0)
		object.expiresAt = math.max(now, tailUntil or cast.tailUntil or now) + 1
		table.insert(targets, ctx.Events.VerbTarget(nil, false, floor, floor, 0, 2, {
			phase = "apply", ground = true, radius = op.radius or 7, echo = object.id, fixture = true, plantedAt = now - grown,
		}))
	end
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, fp.origin, now, part.index)
	end
end

local M = { name = "reap" }

function M.accept(ctx, cast, op, now, _tailUntil)
	fixture(ctx, cast, op, now, _tailUntil)
	local at = cast.contactAt or now
	local published = {
		grown = op.grown or 5,
		from = op.from or 0.3,
		to = op.to or 1.0,
		ripe = op.ripe or 1.0,
		grains = {},
		footprints = {},
	}
	local radius = op.radius or 7
	for _, object in select(ctx, cast, op, at) do
		if object.zone == cast.info.zone then
			local disc = ctx.Tokens.Place({ token = "D-S" }, { caster = object.position }, cast.direction)
			disc.radius = radius
			table.insert(published.grains, { id = object.id, position = object.position, radius = radius, plantedAt = object.plantedAt })
			table.insert(published.footprints, ctx.Tokens.Describe(disc))
		end
	end
	ctx.setHook(cast, "reap", published) -- rides to clients as abilityKit.hook.reap (empty lists when nothing is ripe)
	return nil
end

function M.part(ctx, cast, part, op, partResults, now, params)
	local first = op.part or 1
	if part.index ~= first then
		return false
	end
	local radius = op.radius or 7
	local share = op.damage or 0.5
	local targets, reaped, hits = {}, {}, {}
	local candidates = ctx.candidates(cast)
	cast.hookLog = cast.hookLog or {}
	for _, object in select(ctx, cast, op, now) do
		ctx.Hooks.Remove(cast.hooks, object)
		if object.zone ~= cast.info.zone then
			table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
				phase = "detonate", ground = true, radius = radius, echo = object.id, skipped = true,
			}))
			table.insert(reaped, { id = object.id, position = object.position, growth = 0, skipped = true })
			table.insert(cast.hookLog, { op = "reap", id = object.id, skipped = true })
			continue
		end
		local g, age = growthOf(op, object, now)
		table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
			phase = "detonate", ground = true, radius = radius, echo = object.id, growth = g,
		}))
		table.insert(reaped, { id = object.id, position = object.position, growth = g })
		local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = object.position }, cast.direction)
		fp.radius = radius
		local count = 0
		for _, hit in ctx.Footprints.Query(fp, candidates, params) do
			local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, cast.unit * share * g, "reaped")
			if result then
				result.detonated = true -- never sows (lead condition 3)
				result.reap = object.id
				count += 1
				table.insert(partResults, result)
				table.insert(hits, result)
				table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, object.position, hit.point, 0, 0, {
					phase = "detonate", reap = object.id, damage = result.damage,
				}))
			end
		end
		table.insert(cast.hookLog, { op = "reap", id = object.id, age = age, growth = g, hits = count })
	end
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	if #reaped > 0 then
		ctx.send(cast, "CastPulse", {
			castId = cast.info.castId,
			action = cast.info.action,
			ownerId = cast.info.ownerId,
			kit = cast.info.kit,
			kitId = cast.kitId or "L07",
			point = part.footprint.origin,
			impactAt = now,
			targets = hits,
			beat = "reap",
			reaped = reaped,
			migrated = true,
		})
	end
	if ctx.isStudio then
		-- keyed reapCastId, not castId: the gate's logFor takes the first log row with a cast's castId and `hits`, and a
		-- Reap row ahead of Resolved hid the cast's hits from the zone and edge trials (Studio full1: zone Q 0/10)
		ctx.record(ctx.studioLog, { kind = "Reap", reapCastId = cast.info.castId, reaped = #reaped, hits = ctx.summarizeHits(hits) }, 400)
	end
	return #reaped > 0 -- the planted counts changed: publish the Hooks state
end

return M
