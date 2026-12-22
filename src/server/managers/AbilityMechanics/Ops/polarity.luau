-- Ops/polarity.luau: hook op "polarity" (S55 Lodestar, "Polarity"; batch 7 registry, owner S55, lead approved 10 Dec).
-- Additive: only a kit whose rows (or M1 beats) name `polarity` reaches this module. No hit or target cap; zone-scoped.
--   { op = "polarity", charge = "red" | "blue" | "alt" | "side", lifetime = 6, reach = 18, radius = 8, share = 0.3, snap = 1,
--     swap = bool?, part = n? }
-- Charges: every enemy the part damaged (results not tagged `polarity`) takes a charge. A re-hit overrides the colour and
--   refreshes `lifetime`. "alt" takes the caster's toggle, which flips after every part that charged anyone; "side" charges
--   enemies left of the cast direction (through the part's footprint origin) red and the rest blue.
--   Charges live on the caster's Hooks state (cast.hooks.polarity, keyed by enemy id, generation-checked), so they PERSIST
--   PER CASTER ACROSS CASTS (an M1 charges red, a later E's blue hit pairs with it). Each charge records the caster's zone
--   when it was set; every read drops charges from another zone, so they die when the caster leaves the zone.
-- swap = true (R Pole swap): before this part charges, every live charge of this caster flips red <-> blue.
-- Snap: after the part charges, every red and blue pair within `reach` (plan distance) snaps. Pairing is greedy by
--   distance so that each enemy collides once per part; it is NOT a cap: every enemy that has a valid partner snaps, and a
--   collision's own damage never charges (no loops inside one part; a later part may chain). Per pair: both enemies are
--   Pulled to the floor midpoint (Verbs Pull, distance half the gap, clamped by Verbs; bosses and guardians Stagger per
--   Verbs), a D-S disc of `radius` at the midpoint strikes every enemy of the caster's zone inside it for
--   share x cast.fullDamage (tag "polarity"; overlapping discs all land), and both charges are cleared.
-- Hook state: at acceptance abilityKit.hook.polarity = { charges = { [id] = "red" | "blue" }, reach, radius,
--   footprints = {} }. Each collision appends its disc to hook.polarity.footprints ({ token = "D-S", point, radius, at },
--   H4: the gate and the merged-copy check see the off-part strikes) and is sent as a Mark CastVerb with enemy-less targets
--   { phase = "collide", a, b, point, radius } plus one { phase = "collide", damage } target per struck enemy. Charges
--   set or flipped by a part are sent as enemy-less Mark targets { phase = "charge", chargeOf = id, colour }
--   (inert to EnemyReaction, the stage convention); every polarity target carries `polarity = true`; a cleared charge is { phase = "charge", chargeOf = id, colour = "none" }.
local NAME = "polarity"
local RED, BLUE = "red", "blue"

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function stateOf(cast)
	local hooks = cast.hooks
	hooks.polarity = hooks.polarity or { charges = {}, toggle = RED }
	return hooks.polarity
end

-- Live charges of this caster in the caster's current zone (drops dead, respawned, expired and other-zone entries).
local function live(ctx, cast, now)
	local state = stateOf(cast)
	local out = {}
	for id, entry in state.charges do
		local enemy = entry.enemy
		local dead = now >= entry.expiresAt or enemy.hp <= 0 or enemy.generation ~= entry.generation or enemy.respawnAt
			or entry.zone ~= cast.info.zone
		if dead then
			state.charges[id] = nil
		else
			out[id] = entry
		end
	end
	return out
end

local function publish(ctx, cast, op, now)
	local charges = {}
	for id, entry in live(ctx, cast, now) do
		charges[tostring(id)] = entry.colour
	end
	local existing = cast.hook and cast.hook.polarity
	ctx.setHook(cast, NAME, {
		charges = charges,
		reach = op.reach or 18,
		radius = op.radius or 8,
		footprints = existing and existing.footprints or {},
	})
end

local function sideOf(cast, part, position)
	local d = typeof(part.footprint.direction) == "Vector3" and flat(part.footprint.direction) or flat(cast.direction)
	if d.Magnitude < 1e-4 then
		return RED
	end
	d = d.Unit
	local o = typeof(part.footprint.origin) == "Vector3" and part.footprint.origin or cast.origin
	local rel = flat(position - o)
	-- Right of the direction (FootprintTokens.Turn convention, the cast faces d): d x up points right.
	local rightV = d:Cross(Vector3.yAxis)
	return if rel:Dot(rightV) < 0 then RED else BLUE
end

local function chargeTarget(ctx, id, at, colour)
	return ctx.Events.VerbTarget(nil, false, at, at, 0, 0, { phase = "charge", polarity = true, chargeOf = id, colour = colour })
end

local function run(ctx, cast, part, op, partResults, now, params)
	local state = stateOf(cast)
	local lifetime = op.lifetime or 6
	local reach = op.reach or 18
	local radius = op.radius or 8
	local share = op.share or 0.3
	-- snap scales the Pull to the midpoint (1 = half the gap each). The S55 kit uses 0.1: a full snap regrouped
	-- mobs into later footprints (+7% DPM at share 0, Studio A/B 11 Dec), so the pair only tugs and the lines carry the snap.
	local snap = op.snap or 1
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	local charges = live(ctx, cast, now)

	-- 1. Pole swap: flip every live charge first.
	if op.swap then
		local flipped = 0
		for id, entry in charges do
			entry.colour = if entry.colour == RED then BLUE else RED
			flipped += 1
			table.insert(targets, chargeTarget(ctx, id, entry.enemy.root.Position, entry.colour))
		end
		table.insert(cast.hookLog, { op = NAME, swap = flipped, part = part.index })
	end

	-- 2. Charge every enemy this part damaged.
	local charged, seen = 0, {}
	local toggle = state.toggle or RED
	for _, result in partResults do
		local id = result.enemyId
		if id == nil or result.polarity or seen[id] then
			continue
		end
		seen[id] = true
		local enemy = ctx.Enemies.ById(cast.owner, id)
		if not enemy or enemy.hp <= 0 or enemy.respawnAt or enemy.generation ~= cast.generations[id] then
			continue
		end
		local colour = op.charge
		if colour == "side" then
			colour = sideOf(cast, part, enemy.root.Position)
		elseif colour ~= RED and colour ~= BLUE then
			colour = toggle
		end
		state.charges[id] = {
			enemy = enemy,
			generation = enemy.generation,
			colour = colour,
			zone = cast.info.zone,
			expiresAt = now + lifetime,
		}
		charged += 1
		table.insert(targets, chargeTarget(ctx, id, enemy.root.Position, colour))
	end
	if charged > 0 and op.charge ~= RED and op.charge ~= BLUE and op.charge ~= "side" then
		state.toggle = if toggle == RED then BLUE else RED
	end

	-- 3. Snap every red/blue pair within reach (greedy by distance: each enemy collides once per part; not a cap).
	charges = live(ctx, cast, now)
	local reds, blues = {}, {}
	for id, entry in charges do
		table.insert(if entry.colour == RED then reds else blues, { id = id, entry = entry })
	end
	local pairs_ = {}
	for _, r in reds do
		for _, b in blues do
			local gap = flat(r.entry.enemy.root.Position - b.entry.enemy.root.Position).Magnitude
			if gap <= reach then
				table.insert(pairs_, { r = r, b = b, gap = gap })
			end
		end
	end
	table.sort(pairs_, function(x, y)
		if x.gap ~= y.gap then
			return x.gap < y.gap
		end
		return tostring(x.r.id) .. tostring(x.b.id) < tostring(y.r.id) .. tostring(y.b.id)
	end)
	local used, collisions, hits = {}, 0, 0
	local candidates = ctx.candidates(cast)
	local hook = cast.hook and cast.hook.polarity
	for _, pair in pairs_ do
		if used[pair.r.id] or used[pair.b.id] then
			continue
		end
		used[pair.r.id], used[pair.b.id] = true, true
		local a, b = pair.r.entry.enemy, pair.b.entry.enemy
		local mid = (a.root.Position + b.root.Position) * 0.5
		local floor = ctx.Floor(mid + Vector3.yAxis * 3, params) or Vector3.new(mid.X, part.footprint.origin.Y, mid.Z)
		state.charges[pair.r.id] = nil
		state.charges[pair.b.id] = nil
		collisions += 1
		table.insert(targets, chargeTarget(ctx, pair.r.id, a.root.Position, "none"))
		table.insert(targets, chargeTarget(ctx, pair.b.id, b.root.Position, "none"))
		table.insert(targets, ctx.Events.VerbTarget(nil, false, floor, floor, 0, 0, {
			phase = "collide", polarity = true, a = pair.r.id, b = pair.b.id, point = floor, radius = radius,
		}))
		-- Snap: both slide to the midpoint.
		local toward = ctx.Tokens.Place({ token = "D-S" }, { caster = floor }, cast.direction)
		toward.radius = radius
		for _, group in ctx.Verbs.OnHits({
			generations = cast.generations,
			footprint = toward,
			hooks = cast.hooks,
			castId = cast.info.castId,
			kitId = cast.kitId,
		}, { { verb = "Pull", distance = pair.gap * 0.5 * snap, duration = 0.4 } }, { { enemy = a }, { enemy = b } }, now) do
			ctx.emitVerb(cast, group.verb, group.targets, floor, now, part.index, { polarity = true })
		end
		-- Collide: a D-S disc at the midpoint strikes every zone enemy inside it.
		local disc = ctx.Tokens.Place({ token = "D-S" }, { caster = floor }, cast.direction)
		disc.radius = radius
		for _, f in ctx.Footprints.Query(disc, candidates, params) do
			local r = ctx.applyDamage(cast, now, f.enemy, f.point, cast.fullDamage * share, NAME)
			if r then
				hits += 1
				table.insert(partResults, r)
				table.insert(targets, ctx.Events.VerbTarget(f.enemy.id, f.enemy.guardian, floor, f.point, 0, 0, {
					phase = "collide", polarity = true, damage = r.damage,
				}))
			end
		end
		-- H4 (lead ruling 10 Dec): every collision disc is published as a hook footprint as it happens.
		if hook then
			hook.footprints = hook.footprints or {}
			table.insert(hook.footprints, { token = "D-S", point = floor, origin = floor, radius = radius, at = now, part = part.index })
		end
	end
	table.insert(cast.hookLog, { op = NAME, part = part.index, charged = charged, collisions = collisions, hits = hits })
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

return {
	name = NAME,
	accept = function(ctx, cast, op, now, tailUntil)
		publish(ctx, cast, op, now)
		return nil
	end,
	part = function(ctx, cast, part, op, partResults, now, params)
		return run(ctx, cast, part, op, partResults, now, params)
	end,
}
