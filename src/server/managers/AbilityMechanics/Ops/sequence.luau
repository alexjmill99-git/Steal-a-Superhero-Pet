--!nonstrict
-- Hook op "sequence" (S40 Shifttail, Beast forms; batch 4 registry, lead-approved 2 Dec 09:45). Ops/ child module behind
-- package 2's loader (README at the end of AbilityMechanics/init): accept seam only, no init edit.
--
--   { op = "sequence", counter = "Forms", need = 4, share = 0.5, token = "D-S", scale = 1?, delay = 0.25 }
--
-- On every row (and M1 beat) of the kit. Each caster (cast.hooks = Hooks.For(player, casterKey): the avatar and each
-- team pet separately) keeps a run of distinct slots in cast order. At acceptance:
--   * the run is empty once `counter` has expired (the kit counter's lifetime runs from the last form);
--   * if the run is armed, THIS cast gains the fifth strike, the run empties and nothing else changes (the cast that
--     strikes is the fifth form; it does not start the next run);
--   * otherwise an M1 beat after the first (cast.beat > 1) while M1 is the run's last form is the same form (no change);
--     a slot already in the run starts the run again from that slot; a new slot is appended; `need` distinct slots arm
--     it. `counter` mirrors the run's length (so the HUD counter and its lifetime follow the run).
-- The fifth strike is one extra damaging part appended to cast.parts: token `token` (default D-S) centred on the move's
-- far point (disc or ring: its centre; lane: 8 short of its far end; fan: 0.6 of its radius on its axis; path: its last
-- point; the far point of the move's LAST original part), landing `delay` s after the move's last original part ends,
-- for `share` of the cast's damage, with no verbs. It carries sequence = true. The cast's tail moves to its end plus the
-- row's tail. It is struck through the normal part query (caster's current zone, every enemy in it, no cap).
-- Clients and the gate read abilityKit.hook.sequence = { run = { slots }, forms = #run, need, armed (after this cast),
-- fired (this cast carries the strike), strike = { index, at, endsAt, footprint }?, footprints = { strike footprint } }
-- (H4: the strike's shape for the drawn edge and the edge trial).
-- Studio fixture: player or Workspace attribute SequenceFixture = "on" (every cast carries the strike) or "off" (the op
-- does nothing: no run, no strike). Inert for every kit whose rows do not name the op.

local Workspace = game:GetService("Workspace")

local FIXTURE = "SequenceFixture"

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

-- The far point of one placed footprint, on its floor.
local function farPoint(fp)
	if type(fp) ~= "table" or typeof(fp.origin) ~= "Vector3" then
		return nil
	end
	local dir = if typeof(fp.direction) == "Vector3" and flat(fp.direction).Magnitude > 1e-4 then flat(fp.direction).Unit else nil
	if fp.kind == "lane" and dir then
		return fp.origin + dir * math.max(0, (fp.length or 0) - 8)
	elseif fp.kind == "fan" and dir then
		return fp.origin + dir * (fp.radius or 0) * 0.6
	elseif fp.kind == "path" and type(fp.points) == "table" and #fp.points > 0 then
		return fp.points[#fp.points]
	elseif fp.kind == "multi" and type(fp.parts) == "table" and #fp.parts > 0 then
		return farPoint(fp.parts[#fp.parts])
	end
	return fp.origin
end

local function stateOf(hooks, counter)
	hooks.sequence = hooks.sequence or {}
	local s = hooks.sequence[counter]
	if not s then
		s = { run = {}, armed = false }
		hooks.sequence[counter] = s
	end
	return s
end

local function setCount(ctx, cast, counter, n, now)
	local Hooks = ctx.Hooks
	Hooks.Take(cast.hooks, counter, now)
	if n > 0 then
		local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
		Hooks.Add(cast.hooks, counter, n, rules[counter], now)
	end
end

local function appendStrike(ctx, cast, op, tailUntil)
	-- The move's last original part (latest end) gives the far point and the landing time.
	local last
	for _, part in cast.parts do
		if not part.sequence and (not last or part.endsAt > last.endsAt or (part.endsAt == last.endsAt and part.index > last.index)) then
			last = part
		end
	end
	if not last then
		return tailUntil, nil
	end
	local point = farPoint(last.footprint) or cast.origin
	local fp = ctx.Tokens.Place({ token = op.token or "D-S", scale = op.scale }, { caster = point }, cast.direction)
	local index = 0
	for _, part in cast.parts do
		index = math.max(index, part.index)
	end
	local strikeAt = last.endsAt + math.max(0, op.delay or 0.25)
	local strike = {
		index = index + 1,
		footprint = fp,
		at = strikeAt,
		endsAt = strikeAt,
		share = op.share or 0.5,
		verbs = {},
		sequence = true,
	}
	table.insert(cast.parts, strike)
	ctx.rephase(cast.parts)
	tailUntil = math.max(tailUntil, strikeAt + ((cast.spec and cast.spec.tail) or 0.5))
	return tailUntil, strike
end

return {
	name = "sequence",
	accept = function(ctx, cast, op, now, tailUntil)
		local fixture = fixtureOf(ctx, cast.owner)
		if fixture == "off" then
			return nil
		end
		local counter = op.counter or "Forms"
		local need = op.need or 4
		local s = stateOf(cast.hooks, counter)
		if #s.run > 0 and ctx.Hooks.Value(cast.hooks, counter, now) <= 0 then
			table.clear(s.run) -- the run's lifetime ran out
			s.armed = false
		end
		local slot = (cast.row and cast.row.slot) or (cast.spec and cast.spec.slot) or "?"
		local fired = false
		if s.armed or fixture == "on" then
			fired = true
			if s.armed then
				s.armed = false
				table.clear(s.run)
			end
		else
			local lastSlot = s.run[#s.run]
			local sameString = slot == "M1" and lastSlot == "M1" and (cast.beat or 1) > 1
			if not sameString then
				local seen = table.find(s.run, slot)
				if seen then
					table.clear(s.run)
				end
				table.insert(s.run, slot)
				if #s.run >= need then
					s.armed = true
				end
			end
		end
		local newTail, strike = tailUntil, nil
		if fired then
			newTail, strike = appendStrike(ctx, cast, op, tailUntil)
		end
		-- The counter mirrors the run (refreshed on every form, so the run's lifetime follows the last form).
		if fixture ~= "on" then
			setCount(ctx, cast, counter, #s.run, now)
		end
		local described = strike and ctx.Tokens.Describe(strike.footprint) or nil
		ctx.setHook(cast, "sequence", {
			run = table.clone(s.run),
			forms = #s.run,
			need = need,
			armed = s.armed,
			fired = fired,
			strike = strike and { index = strike.index, at = strike.at, endsAt = strike.endsAt, footprint = described } or nil,
			footprints = if described then { described } else {},
		})
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "sequence", slot = slot, beat = cast.beat, forms = #s.run, armed = s.armed, fired = fired, strike = strike and strike.index or nil })
		ctx.Hooks.Publish(cast.hooks, now)
		return if strike then newTail else nil
	end,
}
