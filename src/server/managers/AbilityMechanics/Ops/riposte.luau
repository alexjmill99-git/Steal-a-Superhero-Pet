--!nonstrict
-- Hook op "riposte" (L02 Rapierfin, The duelist; batch 5 registry, lead-approved 2 Dec 17:30). Ops/ child module behind
-- package 2's loader (README at the end of AbilityMechanics/init): accept and part seams, no init edit.
--
--   { op = "riposte", counter = "Form", need = 3, radius = 8,
--     flourish = { token = "D-S", scale = 0.85, share = 0.6, delay = 0.18, verbs = { ... } }? }
--
-- On every row and M1 beat of the kit (flourish only on the M1 finisher's entry). Per caster (cast.hooks: the avatar
-- and each team pet separately).
--   * Count (part seam): every damaging part of the caster that hits at least one enemy adds 1 to `counter` (the kit
--     counter's max is need - 1 and its lifetime breaks the form). One part is one hit, however many enemies it hits.
--   * Riposte (accept seam): a cast accepted with `counter` at need - 1 opens with a riposte. Its first damaging part
--     (earliest `at`) cannot miss: the target is cast.target when it stands in the caster's current zone, else the zone
--     enemy nearest that part's footprint centre; no enemy in the zone -> no riposte and the counter is kept. The
--     counter empties. In the part seam, if the part's own query did not hit the target, a disc of `radius` centred on
--     the target where it now stands (re-found by id in the caster's zone, else the zone enemy nearest the part's centre)
--     strikes every zone enemy inside it that the part did not already hit, for the part's own damage (damage held: no
--     bonus). Results are tagged `riposte` and join partResults. A CastPulse { riposte = { targetId, footprint } } marks
--     the struck cut for clients either way. The riposte part counts as the third hit: it adds no Form.
--   * Flourish (accept seam): the M1 string is tracked per caster (beat 1 resets it; each beat records whether it hit).
--     At the acceptance of a beat whose entry has `flourish`, when every earlier beat of this string hit (a perfect
--     string), one part is appended: `token` x `scale` centred on the caster, landing `delay` s after the beat's last
--     part ends, for `share` of the cast's damage, with `verbs`. It carries flourish = true. The tail moves to its end
--     plus the row's tail. It is struck through the normal part query (caster's zone, every enemy in it, no cap).
-- Clients and the gate read abilityKit.hook.riposte = { form (before), need, riposte = { part, targetId, point }?,
-- flourish = { index, at, endsAt, footprint }?, perfect, footprints = { riposte disc at the target's acceptance
-- position, flourish } } (H4); the struck disc rides on the CastPulse.
-- Studio fixture: player or Workspace attribute RiposteFixture = "on" (every cast opens with a riposte and every
-- flourish entry fires) or "off" (the op does nothing: no count, no riposte, no flourish). Inert for every kit whose rows
-- do not name the op. No hit or target cap anywhere.

local Workspace = game:GetService("Workspace")

local FIXTURE = "RiposteFixture"

local function fixtureOf(ctx, player)
	if not ctx.isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute(FIXTURE)) or Workspace:GetAttribute(FIXTURE)
	return if value == "on" or value == "off" then value else nil
end

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function stateOf(hooks)
	hooks.riposte = hooks.riposte or { string = {} }
	return hooks.riposte
end

local function hullOf(enemy)
	return enemy and enemy.hull
end

local function positionOf(enemy)
	local hull = hullOf(enemy)
	if hull and hull.Parent then
		return hull.Position
	end
	local root = enemy and enemy.root
	return if root then root.Position else nil
end

-- The zone enemy with this id, or the zone enemy nearest `point` (nil when the zone is empty).
local function findTarget(candidates, id, point)
	local best, bestD = nil, math.huge
	for _, enemy in candidates do
		local pos = positionOf(enemy)
		if pos then
			if id ~= nil and enemy.id == id then
				return enemy
			end
			if point then
				local d = flat(pos - point).Magnitude
				if d < bestD then
					best, bestD = enemy, d
				end
			end
		end
	end
	return best
end

local function firstPart(cast)
	local first
	for _, part in cast.parts do
		if not first or part.at < first.at or (part.at == first.at and part.index < first.index) then
			first = part
		end
	end
	return first
end

local function disc(ctx, cast, point, radius)
	local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = point }, cast.direction)
	fp.radius = radius
	return fp
end

local function appendFlourish(ctx, cast, spec, tailUntil)
	local last
	for _, part in cast.parts do
		if not part.flourish and (not last or part.endsAt > last.endsAt or (part.endsAt == last.endsAt and part.index > last.index)) then
			last = part
		end
	end
	if not last then
		return tailUntil, nil
	end
	local fp = ctx.Tokens.Place({ token = spec.token or "D-S", scale = spec.scale }, { caster = cast.origin }, cast.direction)
	local index = 0
	for _, part in cast.parts do
		index = math.max(index, part.index)
	end
	local at = last.endsAt + math.max(0, spec.delay or 0.18)
	local part = {
		index = index + 1,
		footprint = fp,
		at = at,
		endsAt = at,
		share = spec.share or 0.6,
		verbs = spec.verbs or {},
		flourish = true,
	}
	table.insert(cast.parts, part)
	ctx.rephase(cast.parts)
	tailUntil = math.max(tailUntil, at + ((cast.spec and cast.spec.tail) or 0.5))
	return tailUntil, part
end

return {
	name = "riposte",
	accept = function(ctx, cast, op, now, tailUntil)
		local fixture = fixtureOf(ctx, cast.owner)
		if fixture == "off" then
			return nil
		end
		local Hooks = ctx.Hooks
		local counter = op.counter or "Form"
		local need = op.need or 3
		local state = stateOf(cast.hooks)
		local before = Hooks.Value(cast.hooks, counter, now)

		-- The M1 string: beat 1 starts a new one.
		local beat = cast.beat
		if beat == 1 or beat == nil then
			table.clear(state.string)
		end

		-- Riposte: the third hit opens this cast.
		local riposte = nil
		local described = {}
		if fixture == "on" or before >= need - 1 then
			local part = firstPart(cast)
			if part then
				local candidates = ctx.candidates(cast)
				local aimed = cast.target and findTarget(candidates, cast.target.id, nil)
				local target = aimed or findTarget(candidates, nil, part.footprint and part.footprint.origin or cast.origin)
				local point = target and positionOf(target)
				if target and point then
					if fixture ~= "on" then
						Hooks.Take(cast.hooks, counter, now)
					end
					riposte = { part = part.index, targetId = target.id, point = point }
					cast.riposte = { part = part.index, targetId = target.id, radius = op.radius or 8 }
					table.insert(described, ctx.Tokens.Describe(disc(ctx, cast, point, op.radius or 8)))
				end
			end
		end

		-- Flourish: a perfect string adds one part to the finisher.
		local perfect = false
		local flourish, newTail = nil, tailUntil
		if op.flourish then
			perfect = fixture == "on"
			if not perfect and beat and beat > 1 then
				perfect = true
				for i = 1, beat - 1 do
					if state.string[i] ~= true then
						perfect = false
						break
					end
				end
			end
			if perfect then
				newTail, flourish = appendFlourish(ctx, cast, op.flourish, tailUntil)
				if flourish then
					table.insert(described, ctx.Tokens.Describe(flourish.footprint))
				end
			end
		end

		ctx.setHook(cast, "riposte", {
			form = before,
			need = need,
			riposte = riposte,
			flourish = flourish and { index = flourish.index, at = flourish.at, endsAt = flourish.endsAt, footprint = described[#described] } or nil,
			perfect = perfect,
			footprints = described,
		})
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "riposte", beat = beat, form = before, riposte = riposte and riposte.targetId or nil, flourish = flourish and flourish.index or nil })
		Hooks.Publish(cast.hooks, now)
		return if flourish then newTail else nil
	end,
	part = function(ctx, cast, part, op, partResults, now, params)
		if fixtureOf(ctx, cast.owner) == "off" then
			return false
		end
		local counter = op.counter or "Form"
		local state = stateOf(cast.hooks)
		local isRiposte = cast.riposte and cast.riposte.part == part.index and not cast.riposte.done
		if isRiposte then
			cast.riposte.done = true
			local candidates = ctx.candidates(cast)
			local centre = part.footprint and part.footprint.origin or cast.origin
			local target = findTarget(candidates, cast.riposte.targetId, centre)
			local point = target and positionOf(target)
			if target and point then
				local hit = {}
				for _, r in partResults do
					hit[r.enemyId] = true
				end
				local struck = {}
				local fp = disc(ctx, cast, point, cast.riposte.radius)
				if not hit[target.id] then
					for _, f in ctx.Footprints.Query(fp, candidates, params) do
						if not hit[f.enemy.id] then
							local r = ctx.applyDamage(cast, now, f.enemy, f.point, cast.fullDamage * part.share, "riposte")
							if r then
								hit[f.enemy.id] = true
								table.insert(partResults, r)
								table.insert(struck, r)
							end
						end
					end
				end
				local described = ctx.Tokens.Describe(fp)
				if type(cast.hook) == "table" and type(cast.hook.riposte) == "table" then
					cast.hook.riposte.struck = described
				end
				ctx.pulse(cast, part, now, point, struck, { riposte = { targetId = target.id, footprint = described, redirected = #struck > 0 } })
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "riposte", part = part.index, target = target.id, struck = #struck })
			end
		end
		if cast.beat and not part.flourish then
			state.string[cast.beat] = (state.string[cast.beat] == true) or #partResults > 0
		end
		if #partResults > 0 and not isRiposte then
			ctx.gain(cast, counter, 1, now)
			return true
		end
		return isRiposte
	end,
}
