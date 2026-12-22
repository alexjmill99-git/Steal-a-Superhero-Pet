--!nonstrict
-- Hook op "nodes" (S45 Starlace, Relay; batch 6 registry, lead-approved 3 Dec). Ops/ child module behind package 2's
-- loader (README at the end of AbilityMechanics/init): accept seam only, no init edit.
--
--   { op = "nodes", counter = "Nodes", perNode = 1, spend = bool? }
--
-- Charging is init's own `gain` (counter "Nodes", onHit: +1 for every damaging part that hits; the kit's
-- hook.counters.Nodes = { max = 5, lifetime = 8 }), on every row and M1 beat: the lights along the eel's back.
-- accept (rows that name the op: the CHAIN moves, M1 beats and E): lit = the caster's Nodes counter now. Every part
-- of this cast that carries a `chain` gets a CLONED chain table with jumps += lit x perNode (the kit's tables are
-- never mutated), its endsAt grows by the added jumps x the chain delay, and the returned tailUntil grows by the
-- longest such extension, so the cast still ends on its own (server) clock. With `spend` (E only) the counter is
-- taken after reading (the back lights discharge into the relay); without it (M1) they stay lit.
-- The added jumps are init's own CHAIN jumps (stepChain): zone-scoped through Enemies.Candidates(cast.info.zone),
-- no damage of its own, no footprints of its own, no hit or target cap.
-- Clients read abilityKit.hook.nodes = { lit, added, spent, max }, and the AbilityHook<casterKey> counters.Nodes.
-- Studio fixture: player or Workspace attribute NodesFixture = 0..5 pins `lit` at acceptance (gate runs); a
-- spending cast still empties the real counter. Inert for every kit whose rows do not name the op.

local Workspace = game:GetService("Workspace")

local FIXTURE = "NodesFixture"
local Stats = { casts = 0, added = 0, spent = 0 }

local function fixtureOf(ctx, player)
	if not ctx.isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute(FIXTURE)) or Workspace:GetAttribute(FIXTURE)
	if type(value) == "number" then
		return math.clamp(math.floor(value), 0, 5)
	end
	return nil
end

return {
	name = "nodes",
	Stats = Stats,
	accept = function(ctx, cast, op, now, tailUntil)
		local counter = op.counter or "Nodes"
		local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
		local max = (rules[counter] and rules[counter].max) or 5
		local real = ctx.Hooks.Value(cast.hooks, counter, now)
		local fixture = fixtureOf(ctx, cast.owner)
		local lit = math.clamp(fixture or real, 0, max)
		local per = op.perNode or 1
		local added = lit * per
		local extend = 0
		if added > 0 then
			for _, part in cast.parts or {} do
				if type(part.chain) == "table" then
					local chain = table.clone(part.chain)
					chain.jumps = (chain.jumps or 3) + added
					part.chain = chain
					local grow = added * (chain.delay or ctx.Verbs.CHAIN_DELAY)
					part.endsAt = (part.endsAt or part.at) + grow
					extend = math.max(extend, grow)
				end
			end
		end
		local spent = false
		if op.spend and real > 0 then
			ctx.Hooks.Take(cast.hooks, counter, now)
			spent = true
			Stats.spent += 1
		end
		Stats.casts += 1
		Stats.added += added
		ctx.setHook(cast, "nodes", { lit = lit, added = added, spent = spent, max = max })
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "nodes", lit = lit, real = real, added = added, spent = spent, fixture = fixture })
		if spent then
			ctx.Hooks.Publish(cast.hooks, now)
		end
		if extend > 0 and type(tailUntil) == "number" then
			return tailUntil + extend
		end
		return nil
	end,
}
