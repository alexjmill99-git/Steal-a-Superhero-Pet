--!nonstrict
-- Hook op "spears" (P02 Spearwing Gyrfalcon, "Planted spears"; batch 7 registry, lead-approved 10 Dec). Ops/ child module
-- behind package 2's loader (README at the end of AbilityMechanics/init): accept and part seams only, no init edit.
-- Inert for every kit whose rows do not name it. No hit or target cap; damage scoped to the caster's current zone.
--
--   { op = "spears" }                                       accept only: prune and publish (every row and M1 beat)
--   { op = "spears", plant = { at, count, ... }, lifetime = 6, part = n? }
--   { op = "spears", pull = "centre" | "caster", share = 0.05, width = 6, part = n }
--
-- Spears are Hooks planted objects of kind "Spear" (one Hooks state per caster: the avatar and each team pet keep their
-- own), planted through init's plantMany (floor drop, zone recorded, ground Mark apply { ground, radius, echo = id }).
--
-- PLANT: after the part (MULTI part `part` when named), one Spear per point, whether or not the part hit anything
-- ("spears that land stay planted"), for `lifetime` s. Points come from the part's placed footprint only, so clients
-- can draw them from the accept summary:
--   at = "abreast"  `count` points at `frac` (0.8) of the fan radius / lane length, spread `spread` deg (fan) or
--                   `gap` studs (lane) across the aim (M1 finisher: three abreast).
--   at = "row"      `count` points in a straight row through the disc's centre, turned `slant` deg (40) off the aim,
--                   from -`frac` to +`frac` (0.8) of the radius, alternating `zig` studs (3) either side (E).
--   at = "arc"      `count` points on the fan's arc at `frac` (0.85) of its radius, over `fill` (0.85) of its opening (F).
--   at = "grid"     `count` points in rows of `files` down the lane from `from` (0.15) to `to` (0.95) of its length,
--                   across `across` (0.8) of its width, alternate rows staggered half a file (Q volleys).
-- The live-spear count is planted art, never a cap on damage or targets: every planted spear is a server object and
-- every one is pulled. (Clients draw at most the nearest spears that fit the per-cast pool budget; that is a drawing
-- limit only. Decisions: D:\Roblox\SuperheroPets\ability\P02\PROGRESS.md.)
--
-- PULL (part `part`): every Spear of this caster that an EARLIER cast planted and that was live at this cast's accept
-- (the snapshot) and is still live now is removed (pulled free) and flies to the target: `pull = "centre"` the pull
-- part's footprint centre (R: the talon cross centre), `pull = "caster"` the caster's floor point (Q). It strikes a
-- line on the way: a lane from the spear to the target, `width` wide, as long as the distance; every enemy of the
-- caster's current zone inside takes cast.fullDamage x `share` (tag "spear"). Overlapping lines all hit (no cap).
-- A cast never pulls its own spears. Events: one Mark CastVerb per pulling part: per spear a target
-- { phase = "detonate", ground, radius, echo = id, spear = true, to } (clients clear its mark), per enemy hit
-- { phase = "strike", spear = id, damage }.
--
-- ZONE: spears die when the caster leaves the zone (lead condition, 10 Dec): every accept of a spears row first removes
-- this caster's spears planted in any other zone (no damage). A pull never strikes from another zone.
--
-- ACCEPT (once per cast): abilityKit.hook.spears = {
--   live = { { id, position, expiresAt } } (this caster's spears after the prune: clients sync their drawn spears to it),
--   pruned = { id },
--   pull = { part, to, spears = { { id, position } }, footprints = { lane per spear } }?   (H4: the lines strike from
--          the spears, not from the cast's own parts, so the gate measures them),
--   plants = { { part, lifetime, points = { Vector3 } } } (where this cast will plant, before the floor drop) }.
-- Studio: Spears.Log keeps the last 64 entries.

local Spears = { name = "spears" }
Spears.Log = {}

local KIND = "Spear"
local RADIUS = 2.5 -- the ground mark under a planted spear (art only; a spear itself never damages where it stands)

local function log(ctx, entry)
	if not ctx.isStudio then
		return
	end
	table.insert(Spears.Log, entry)
	if #Spears.Log > 64 then
		table.remove(Spears.Log, 1)
	end
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function unit(v, fallback)
	local f = flat(v)
	return if f.Magnitude > 1e-4 then f.Unit else fallback
end

local function turn(d, deg)
	local a = math.rad(deg)
	local r = Vector3.new(-d.Z, 0, d.X)
	return (d * math.cos(a) + r * math.sin(a)).Unit
end

local function aimOf(cast)
	return unit(cast.direction or -Vector3.zAxis, -Vector3.zAxis)
end

local function partByIndex(cast, index)
	for _, part in cast.parts or {} do
		if part.index == index then
			return part
		end
	end
	return nil
end

local function firstPart(cast)
	local best
	for _, part in cast.parts or {} do
		if not best or part.index < best.index then
			best = part
		end
	end
	return best
end

local function centreOf(fp)
	local d = unit(fp.direction or -Vector3.zAxis, -Vector3.zAxis)
	if fp.kind == "lane" or fp.kind == "path" then
		return fp.origin + d * ((fp.length or 0) * 0.5)
	end
	return fp.origin
end

-- The plant points for one entry on one part's footprint (horizontal positions at the footprint's floor height).
local function plantPointsFor(fp, spec)
	local points = {}
	if type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" then
		return points
	end
	local aim = unit(fp.direction or -Vector3.zAxis, -Vector3.zAxis)
	local side = Vector3.new(-aim.Z, 0, aim.X)
	local count = math.max(1, math.floor(spec.count or 3))
	local at = spec.at or "abreast"
	if at == "abreast" then
		local frac = spec.frac or 0.8
		for i = 1, count do
			local s = i - (count + 1) * 0.5
			if fp.kind == "fan" then
				table.insert(points, fp.origin + turn(aim, s * (spec.spread or 12)) * ((fp.radius or 24) * frac))
			else
				local reach = if fp.kind == "disc" then (fp.radius or 16) * frac else (fp.length or 24) * frac
				table.insert(points, fp.origin + aim * reach + side * (s * (spec.gap or 4)))
			end
		end
	elseif at == "row" then
		local r = (fp.radius or 22) * (spec.frac or 0.8)
		local rowDir = turn(aim, spec.slant or 40)
		local across = Vector3.new(-rowDir.Z, 0, rowDir.X)
		local c = centreOf(fp)
		for i = 1, count do
			local u = if count > 1 then (i - 1) / (count - 1) else 0.5
			local zig = (spec.zig or 3) * (if i % 2 == 1 then -1 else 1)
			table.insert(points, c + rowDir * (-r + 2 * r * u) + across * zig)
		end
	elseif at == "arc" then
		local r = (fp.radius or 42) * (spec.frac or 0.85)
		local open = (fp.angle or 160) * (spec.fill or 0.85)
		for i = 1, count do
			local u = if count > 1 then (i - 1) / (count - 1) else 0.5
			table.insert(points, fp.origin + turn(aim, -open * 0.5 + open * u) * r)
		end
	elseif at == "grid" then
		local files = math.max(1, math.floor(spec.files or 4))
		local rows = math.max(1, math.ceil(count / files))
		local length = fp.length or 130
		local width = (fp.width or 34) * (spec.across or 0.8)
		local from, to = spec.from or 0.15, spec.to or 0.95
		local n = 0
		for row = 1, rows do
			local u = if rows > 1 then (row - 1) / (rows - 1) else 0.5
			local along = length * (from + (to - from) * u)
			local stagger = if row % 2 == 0 then 0.5 else 0
			for f = 1, files do
				n += 1
				if n > count then
					break
				end
				local v = if files > 1 then ((f - 1 + stagger) / files) - 0.5 + 0.5 / files else 0
				table.insert(points, fp.origin + aim * along + side * (width * v))
			end
		end
	end
	return points
end

local function opsOf(cast, op)
	local list = cast.spec and cast.spec.hookOps
	return if type(list) == "table" then list else { op }
end

local function targetFor(cast, op, part)
	if op.pull == "centre" and part and part.footprint then
		return centreOf(part.footprint)
	end
	return cast.casterFloor or cast.origin
end

local function lineFootprint(ctx, from, to, width)
	local d = flat(to - from)
	if d.Magnitude < 0.5 then
		return nil
	end
	local lane = ctx.Tokens.Place({ token = "L-S" }, { caster = Vector3.new(from.X, to.Y, from.Z) }, d.Unit)
	lane.width = width
	lane.length = d.Magnitude
	return lane
end

function Spears.accept(ctx, cast, op, now, tailUntil)
	if cast.spearsAccepted then
		return nil -- one summary per cast, whatever the number of entries in the row
	end
	cast.spearsAccepted = true
	local zone = cast.info.zone
	local castId = cast.info.castId
	local info = { live = {}, pruned = {}, plants = {} }
	-- Spears die when the caster leaves the zone (lead condition 2): prune before anything reads them.
	for _, object in ctx.Hooks.Planted(cast.hooks, KIND, now) do
		if object.zone ~= zone then
			ctx.Hooks.Remove(cast.hooks, object)
			table.insert(info.pruned, object.id)
		end
	end
	local live = ctx.Hooks.Planted(cast.hooks, KIND, now)
	for _, object in live do
		table.insert(info.live, { id = object.id, position = object.position, expiresAt = object.expiresAt })
	end
	local pulls = 0
	for _, entry in opsOf(cast, op) do
		if entry.op ~= "spears" then
			continue
		end
		if entry.plant then
			local part = if entry.part then partByIndex(cast, entry.part) else firstPart(cast)
			if part and part.footprint then
				table.insert(info.plants, {
					part = part.index,
					lifetime = entry.lifetime or 6,
					points = plantPointsFor(part.footprint, entry.plant),
				})
			end
		end
		if entry.pull and not cast.spearsPull then
			local part = if entry.part then partByIndex(cast, entry.part) else firstPart(cast)
			local to = targetFor(cast, entry, part)
			local snapshot, list, footprints = {}, {}, {}
			for _, object in live do
				if object.castId ~= castId and object.zone == zone then
					table.insert(snapshot, object)
					table.insert(list, { id = object.id, position = object.position })
					local lane = lineFootprint(ctx, object.position, to, entry.width or 6)
					if lane then
						table.insert(footprints, ctx.Tokens.Describe(lane))
					end
				end
			end
			cast.spearsPull = { op = entry, part = part and part.index, to = to, snapshot = snapshot, done = false }
			info.pull = { part = part and part.index, to = to, spears = list, footprints = footprints }
			info.footprints = footprints -- H4: the gate reads hook.<op>.footprints
			pulls = #list
		end
	end
	ctx.setHook(cast, "spears", info) -- rides to clients as abilityKit.hook.spears
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "spears", phase = "accept", live = #info.live, pruned = #info.pruned, pull = pulls, plants = #info.plants })
	log(ctx, { phase = "accept", castId = castId, live = #info.live, pruned = #info.pruned, pull = pulls })
	return nil
end

local function pull(ctx, cast, part, state, partResults, now, params)
	state.done = true
	local op = state.op
	local zone = cast.info.zone
	local to = if op.pull == "centre" then centreOf(part.footprint) else (cast.casterFloor or cast.origin)
	local targets = {}
	local candidates
	local damage = (cast.fullDamage or 0) * (op.share or 0.05)
	local struck, hits = 0, 0
	for _, object in state.snapshot do
		if now >= object.expiresAt or not table.find(cast.hooks.planted, object) then
			continue -- expired or already gone: nothing to pull
		end
		ctx.Hooks.Remove(cast.hooks, object)
		if object.zone ~= zone then
			table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
				phase = "detonate", ground = true, radius = RADIUS, echo = object.id, spear = true, skipped = true,
			}))
			continue
		end
		struck += 1
		table.insert(targets, ctx.Events.VerbTarget(nil, false, object.position, to, 0, 0, {
			phase = "detonate", ground = true, radius = RADIUS, echo = object.id, spear = true, to = to,
		}))
		local lane = lineFootprint(ctx, object.position, to, op.width or 6)
		if lane then
			candidates = candidates or ctx.candidates(cast)
			for _, hit in ctx.Footprints.Query(lane, candidates, params) do
				local result = ctx.applyDamage(cast, now, hit.enemy, hit.point, damage, "spear")
				if result then
					hits += 1
					table.insert(partResults, result)
					table.insert(targets, ctx.Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, object.position, hit.point, 0, 0, {
						phase = "strike", spear = object.id, damage = result.damage,
					}))
				end
			end
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "spears", phase = "pull", part = part.index, spears = struck, hits = hits })
	log(ctx, { phase = "pull", castId = cast.info.castId, part = part.index, spears = struck, hits = hits })
	if #targets > 0 then
		ctx.emitVerb(cast, "Mark", targets, part.footprint and part.footprint.origin or to, now, part.index)
	end
	return #targets > 0
end

function Spears.part(ctx, cast, part, op, partResults, now, params)
	local changed = false
	local state = cast.spearsPull
	if op.pull and state and not state.done and (state.part == nil or state.part == part.index) then
		changed = pull(ctx, cast, part, state, partResults, now, params) or changed
	end
	if op.plant and part.footprint then
		local points = plantPointsFor(part.footprint, op.plant)
		if #points > 0 then
			ctx.plant(cast, part, { kind = KIND, lifetime = op.lifetime or 6, radius = RADIUS }, points, now, params)
			changed = true
			log(ctx, { phase = "plant", castId = cast.info.castId, part = part.index, count = #points })
		end
	end
	return changed
end

return Spears
