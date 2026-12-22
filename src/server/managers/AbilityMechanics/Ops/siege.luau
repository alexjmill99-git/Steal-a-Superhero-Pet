--!nonstrict
-- Hook op "siege" (L17 Sunbastion, Siege; batch 6 registry, lead-approved 3 Dec). Ops/ child module behind package 2's
-- loader (README at the end of AbilityMechanics/init): accept and part seams only, no init edit.
--
--   { op = "siege", share = 0.5, lifetime = 6, plant = { forward, side = 0, length, height, part? }? }
--   on every row and M1 beat of the L17 kit.
--
-- Walls are Hooks planted objects of kind "SiegeWall" (one Hooks state per caster: the avatar and each team pet keep
-- their own). A wall is a straight base line across the cast's aim: { position (base centre, on the floor), axis (unit,
-- along the wall), length, height, castId, zone }.
--
-- PLANT (rows with `plant`; M1 finisher and R): after MULTI part `plant.part` (default: the last damaging part) one
-- wall is planted at the planting part's footprint origin + aim x forward + right x side, dropped to the floor, for
-- `lifetime` s. No cap on live walls. Event: a ground Mark apply { ground, radius = length / 2, echo = id, wall = true }.
-- KNOCK (every row): after each damaging part, every live wall of this caster that an EARLIER cast planted, whose
-- base line meets the part's footprint (5 samples along the line, Tokens.Contains), is removed (so it is knocked once)
-- and falls: a lane strike from the wall's base centre, width = wall length, length = wall height, direction = the
-- wall's normal pointing away from the striking part's footprint origin. Damage = cast damage x part share x `share`,
-- every enemy of the caster's current zone inside it (no hit or target cap); the results join partResults. A wall
-- planted in a zone the caster has left is removed without damage (a skipped ground detonate, so clients clear it).
-- Events: one Mark CastVerb per part: per wall a target { phase = "strike", wall = id, footprint } (no `ground`) and per
-- enemy hit { phase = "detonate", wall = id, damage }; skipped walls { phase = "detonate", ground, echo, skipped }.
--
-- ACCEPT: abilityKit.hook.siege = { walls = { live walls: id, a, b, height, expiresAt }, knocks = { { id, part,
-- footprint } } (predicted from the parts' placed footprints), footprints = { lane footprints } (H4: the falls strike
-- from the walls, not from the cast's own parts), plant = { a, b, height, part } (where this cast will plant) }.
-- Studio: Siege.Log keeps the last 64 entries. Inert for every kit whose rows do not name the op.

local Siege = { name = "siege" }
Siege.Log = {}

local KIND = "SiegeWall"
local SAMPLES = { -0.5, -0.25, 0, 0.25, 0.5 }

local function log(ctx, entry)
	if not ctx.isStudio then
		return
	end
	table.insert(Siege.Log, entry)
	if #Siege.Log > 64 then
		table.remove(Siege.Log, 1)
	end
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function aimOf(cast)
	local d = flat(cast.direction or -Vector3.zAxis)
	return if d.Magnitude > 1e-4 then d.Unit else -Vector3.zAxis
end

local function plantPart(cast, op)
	local spec = op.plant
	if type(spec) ~= "table" then
		return nil
	end
	if spec.part then
		for _, part in cast.parts do
			if part.index == spec.part then
				return part
			end
		end
		return nil
	end
	local last
	for _, part in cast.parts do
		if not last or part.index > last.index then
			last = part
		end
	end
	return last
end

-- The planted wall's base line for this cast (before the floor drop).
local function plantLine(cast, op, part)
	local spec = op.plant
	local aim = aimOf(cast)
	local right = Vector3.new(-aim.Z, 0, aim.X)
	local fp = part.footprint
	local centre = fp.origin + aim * (spec.forward or 0) + right * (spec.side or 0)
	return centre, right, spec.length or 30, spec.height or 14
end

local function endsOf(wall)
	local half = wall.axis * (wall.length * 0.5)
	return wall.position - half, wall.position + half
end

local function meets(ctx, fp, wall)
	local lift = ctx.Tokens.SLAB_LIFT or 1.5
	for _, s in SAMPLES do
		local p = wall.position + wall.axis * (wall.length * s) + Vector3.new(0, lift, 0)
		if ctx.Tokens.Contains(fp, p, 0) then
			return true
		end
	end
	return false
end

-- The fall: a lane from the wall's base centre along its normal, away from the striking footprint's origin.
local function fallFootprint(ctx, fp, wall, cast)
	local normal = Vector3.new(-wall.axis.Z, 0, wall.axis.X)
	local away = flat(wall.position - fp.origin)
	if away.Magnitude < 1e-3 then
		away = aimOf(cast)
	end
	if normal:Dot(away) < 0 then
		normal = -normal
	end
	local lane = ctx.Tokens.Place({ token = "L-S" }, { caster = wall.position }, normal)
	lane.width = wall.length
	lane.length = wall.height
	return lane
end

local function liveWalls(ctx, cast, now)
	return ctx.Hooks.Planted(cast.hooks, KIND, now)
end

function Siege.accept(ctx, cast, op, now, tailUntil)
	if cast.siegeAccepted then
		return nil -- one hook summary per cast (the op sits once on each row)
	end
	cast.siegeAccepted = true
	local info = { walls = {}, knocks = {}, footprints = {} }
	local castId = cast.info.castId
	local live = liveWalls(ctx, cast, now)
	for _, wall in live do
		local a, b = endsOf(wall)
		table.insert(info.walls, { id = wall.id, a = a, b = b, height = wall.height, expiresAt = wall.expiresAt })
	end
	local taken = {}
	local parts = table.clone(cast.parts)
	table.sort(parts, function(x, y)
		return (x.at or 0) < (y.at or 0) or ((x.at or 0) == (y.at or 0) and x.index < y.index)
	end)
	for _, part in parts do
		for _, wall in live do
			if taken[wall] or wall.castId == castId or wall.zone ~= cast.info.zone then
				continue
			end
			if part.footprint and meets(ctx, part.footprint, wall) then
				taken[wall] = true
				local lane = ctx.Tokens.Describe(fallFootprint(ctx, part.footprint, wall, cast))
				table.insert(info.knocks, { id = wall.id, part = part.index, footprint = lane })
				table.insert(info.footprints, lane)
			end
		end
	end
	local pp = plantPart(cast, op)
	if pp then
		local centre, axis, length, height = plantLine(cast, op, pp)
		info.plant = { a = centre - axis * (length * 0.5), b = centre + axis * (length * 0.5), height = height, part = pp.index }
	end
	ctx.setHook(cast, "siege", info) -- rides to clients as abilityKit.hook.siege
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "siege", phase = "accept", walls = #info.walls, knocks = #info.knocks, plant = info.plant ~= nil })
	log(ctx, { phase = "accept", castId = castId, walls = #info.walls, knocks = #info.knocks })
	return nil
end

function Siege.part(ctx, cast, part, op, partResults, now, params)
	local castId = cast.info.castId
	local zone = cast.info.zone
	local targets = {}
	local changed = false
	cast.hookLog = cast.hookLog or {}
	local candidates
	-- Knock: walls from earlier casts whose base line this part's footprint meets.
	for _, wall in liveWalls(ctx, cast, now) do
		if wall.castId == castId or not part.footprint or not meets(ctx, part.footprint, wall) then
			continue
		end
		ctx.Hooks.Remove(cast.hooks, wall) -- removed first: a wall is knocked once
		changed = true
		if wall.zone ~= zone then
			table.insert(targets, ctx.Events.VerbTarget(nil, false, wall.position, wall.position, 0, 0, {
				phase = "detonate", ground = true, radius = wall.length * 0.5, echo = wall.id, wall = true, skipped = true,
			}))
			table.insert(cast.hookLog, { op = "siege", phase = "knock", id = wall.id, skipped = true })
			log(ctx, { phase = "skip", castId = castId, id = wall.id })
			continue
		end
		local lane = fallFootprint(ctx, part.footprint, wall, cast)
		table.insert(targets, ctx.Events.VerbTarget(nil, false, wall.position, wall.position, 0, 0, {
			phase = "strike", wall = wall.id, footprint = ctx.Tokens.Describe(lane),
		}))
		candidates = candidates or ctx.candidates(cast)
		local damage = cast.fullDamage * (part.share or 1) * (op.share or 0.5)
		local hits = 0
		for _, hit in ctx.Footprints.Query(lane, candidates, params) do
			local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, damage, "toppled")
			if result then
				hits += 1
				table.insert(partResults, result)
				table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, wall.position, hit.point, 0, 0, {
					phase = "detonate", wall = wall.id, damage = result.damage,
				}))
			end
		end
		table.insert(cast.hookLog, { op = "siege", phase = "knock", id = wall.id, part = part.index, hits = hits })
		log(ctx, { phase = "knock", castId = castId, id = wall.id, part = part.index, hits = hits })
	end
	-- Plant: this cast's wall after its planting part.
	local pp = plantPart(cast, op)
	if pp and pp.index == part.index and not cast.siegePlanted then
		cast.siegePlanted = true
		local centre, axis, length, height = plantLine(cast, op, part)
		local floor = (params and ctx.Floor(centre + Vector3.new(0, 3, 0), params)) or centre
		local wall = ctx.Hooks.Plant(cast.hooks, {
			kind = KIND, position = floor, axis = axis, length = length, height = height,
			lifetime = op.lifetime or 6, castId = castId, zone = zone, radius = length * 0.5,
		}, now)
		changed = true
		table.insert(targets, ctx.Events.VerbTarget(nil, false, floor, floor, 0, wall.lifetime, {
			phase = "apply", ground = true, radius = length * 0.5, echo = wall.id, wall = true,
		}))
		table.insert(cast.hookLog, { op = "siege", phase = "plant", id = wall.id, position = floor, zone = zone, expiresAt = wall.expiresAt })
		log(ctx, { phase = "plant", castId = castId, id = wall.id })
	end
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint and part.footprint.origin or Vector3.zero, now, part.index)
	end
	return changed
end

return Siege
