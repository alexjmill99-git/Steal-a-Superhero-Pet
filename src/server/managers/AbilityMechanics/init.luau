-- Pet ability overhaul, package 2: server combat mechanics for migrated kits.
-- Design: reference-analysis/build/production/pet-ability-overhaul.md ("Scale by slot", "Footprint tokens",
-- "Mechanics", "Delivery archetypes", law 10). Seams: pet-ability-overhaul/foundation-interfaces.md.
--
-- Gate: a cast runs here only when its kit is migrated
-- (AbilityKits.IsMigrated). Every other cast stays on the legacy PetCombatManager path, untouched.
-- PetCombatManager binds its damage application, event fan-out and session table through Bind().
--
-- Cast clock (server time): accepted at windupAt; releaseAt = windupAt + wind-up (+0.15 s Heavy);
-- the first damaging frame contactAt = releaseAt + travel, or the end of the caster's move + travel;
-- each MULTI part lands `at` seconds after contactAt; tailUntil = last part + tail. Tails add no hits.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Kits = require(Shared.Pets.AbilityKits)
local Tokens = require(Shared.Pets.FootprintTokens)
local Events = require(Shared.Pets.AbilityEvents)
local Starters = require(Shared.Pets.Starters)
local Targeting = require(Shared.BatTargeting)
local Tuning = require(Shared.CompanionTuning)
local Geometry = require(script.Parent.BatCombatGeometry)
local Enemies = require(script.Parent.EnemyService)
local CastAdvisor = require(script.Parent.PetCastAdvisor)
local Lane = require(script.Parent.TeamCastLane)
local Footprints = require(script.Footprints)
local Verbs = require(script.Verbs)
local Movement = require(script.CasterMovement)
local Combos = require(script.Combos)
local Tempo = require(script.Tempo)
local Hooks = require(script.Hooks)

-- Ops/ (coordinator ruling #3751): one child ModuleScript per hook op, loaded at the end of this file. The README with
-- the module shape, seams, call order and ctx is the comment block at that loader.
local Ops = {} -- op name -> Ops/<op>.luau module
local opCtx = {} -- the ctx every op seam receives (filled by the loader; host and PetRoles at Bind)
local opTicks = {} -- planted object kind -> an op's tick seam
local opTaken = {} -- op name -> true when its module has a taken seam
local tailCasts = {} -- resolved casts whose row names an op with a tail seam, until their tail ends

local Mechanics = {
	Tokens = Tokens,
	Events = Events,
	Tempo = Tempo,
	Combos = Combos,
	Movement = Movement,
	Verbs = Verbs,
	Hooks = Hooks,
	Footprints = Footprints,
}

local isStudio = RunService:IsStudio()
local host -- bound by PetCombatManager

-- Per-cast hook state that clients need (batch 1, S35 gap G5). An op that decides something at acceptance (a roll,
-- a stack count, a chosen target) records it with setHook(cast, "<name>", value), and it rides to every observer as
-- abilityKit.hook.<name> on CastAccepted. Only values set before CastAccepted fires are sent. Inert for kits whose ops
-- set nothing: the field is then absent.
local function setHook(cast, name, value)
	cast.hook = cast.hook or {}
	cast.hook[name] = value
end
Mechanics.SetHook = setHook
local casts = {} -- castId -> migrated cast
local combos = {} -- [player] = { [casterKey] = combo state }
local studioLog = {} -- Studio only: one record per resolved, canceled or rejected migrated cast
local studioEvents = {} -- Studio only: every migrated event sent

local UP = Vector3.yAxis
local SHARED_LOCK = 0.22 -- derived: PetCombatManager (proposal: echowing/combat.md)
local SOLO_DAMAGE = 0.75 -- owner: 14-superhero-pets.md
local PET_MOVE_RADIUS = 1.0 -- proposal: pets have no server body; CompanionMotion sweeps 0.55
local NO_CRIT = setmetatable({}, { __index = function()
	return false
end })

local function flat(v)
	return Vector3.new(v.X, 0, v.Z)
end

local function record(list, entry, cap)
	table.insert(list, entry)
	if #list > cap then
		table.remove(list, 1)
	end
end

-- ── Gate ─────────────────────────────────────────────────────────────────────────────────────────

function Mechanics.Enabled()
	return Kits.Enabled()
end

local function manualKitId(player)
	if isStudio then
		local fixture = player:GetAttribute("AbilityFixtureKit")
		if type(fixture) == "string" and fixture ~= "" then
			return fixture
		end
	end
	return player:GetAttribute("BatKit")
end

local function petKitId(player, species)
	if isStudio and player:GetAttribute("AbilityFixturePet") == species then
		return player:GetAttribute("AbilityFixturePetKit") or "T00"
	end
	return species
end

-- The request-path adapter: a migrated row shaped like a legacy move for PetCombatManager.validate.
function Mechanics.ManualMove(player, slot)
	if not Kits.Enabled() then
		return nil
	end
	local kitId = manualKitId(player)
	if not Kits.IsMigrated(kitId) then
		return nil
	end
	local kit = Kits.Get(kitId)
	local row = kit and Kits.Row(kit, slot)
	if not row then
		return nil
	end
	return { id = row.id, slot = row.index, level = row.level, mechanics = row, kit = kit }
end

function Mechanics.PetKit(player, species)
	if not Kits.Enabled() then
		return nil
	end
	local kitId = petKitId(player, species)
	return if Kits.IsMigrated(kitId) then Kits.Get(kitId) else nil
end

-- ── Helpers ──────────────────────────────────────────────────────────────────────────────────────

local function comboFor(player, key)
	local byPlayer = combos[player]
	if not byPlayer then
		byPlayer = {}
		combos[player] = byPlayer
	end
	local combo = byPlayer[key]
	if not combo then
		combo = Combos.New()
		byPlayer[key] = combo
	end
	return combo
end

local function moveKey(player, casterKey)
	return if casterKey == "avatar" then "avatar:" .. player.UserId else "pet:" .. player.UserId .. ":" .. casterKey
end

local function chooseTarget(position, enemies, range)
	local list = table.create(#enemies)
	for _, enemy in enemies do
		table.insert(list, { id = enemy.id, generation = enemy.generation, cframe = enemy.hull.CFrame, size = enemy.hull.Size, enemy = enemy })
	end
	local chosen = Targeting.Select(position, list, nil, range)
	return chosen and chosen.enemy
end

local function logEvent(kind, payload)
	if isStudio then
		record(studioEvents, { kind = kind, at = Workspace:GetServerTimeNow(), payload = payload }, 600)
	end
end

local function send(cast, kind, payload)
	logEvent(kind, payload)
	host.share(cast, kind, payload)
end

local function summarizeHits(results)
	local out = {}
	for _, r in results do
		table.insert(out, { id = r.enemyId, damage = r.damage, crit = r.crit, hp = r.hp })
	end
	return out
end

-- Merge row-level enemy verbs with a MULTI part's own.
local function partVerbs(spec, partSpec)
	local list = {}
	for _, v in spec.verbs or {} do
		if not Verbs.IsCasterSide(v) or v.verb ~= "Guard" then
			table.insert(list, v)
		end
	end
	for _, v in (partSpec and partSpec.verbs) or {} do
		table.insert(list, v)
	end
	return list
end

-- Damaging parts in time order: { index, footprint, at, share, verbs }.
local function buildParts(spec, footprint, contactAt)
	local parts = {}
	if footprint.kind == "multi" then
		local count = #footprint.parts
		for index, placed in footprint.parts do
			local partSpec = spec.footprint.parts[index]
			table.insert(parts, {
				index = index,
				footprint = placed,
				at = contactAt + (partSpec.at or 0),
				share = partSpec.damage or 1 / count,
				verbs = partVerbs(spec, partSpec),
				sweep = placed.sweep,
				chain = partSpec.chain,
				jinx = partSpec.jinx, -- S35 luck: a part that hits only the neighbours of this cast's marks
				bank = partSpec.bank, -- S12 ricochet: a bank point; a bank that strikes an enemy counts one ricochet
				catch = partSpec.catch, -- S12 ricochet: the catch, scaled by the ricochets before it
				fromAbove = partSpec.fromAbove, -- S30 crit: a part delivered from above (guaranteed critical with the op)
			})
		end
		table.sort(parts, function(a, b)
			return if a.at == b.at then a.index < b.index else a.at < b.at
		end)
	else
		table.insert(parts, {
			index = 1,
			footprint = footprint,
			at = contactAt,
			share = 1,
			verbs = partVerbs(spec, nil),
			sweep = footprint.sweep,
			chain = spec.footprint.chain,
			fromAbove = spec.footprint.fromAbove, -- S30 crit (single-shape rows and M1 beats tag their footprint)
		})
	end
	-- A sweeping part damages until its front finishes; a chain until its last jump (upper bound).
	for ordinal, part in parts do
		part.endsAt = part.at
			+ (if part.sweep then part.sweep.duration * part.sweep.passes else 0)
			+ (if part.chain then (part.chain.jumps or 3) * (part.chain.delay or Verbs.CHAIN_DELAY) else 0)
		-- Cast Director: each later damaging part of a multi-part move is a new phase (one extra impact
		-- frame per phase on an Ultimate). The first damaging part is the cast's own contact, not a phase.
		part.phase = if ordinal > 1 and parts[ordinal - 1].at < part.at then ordinal else nil
	end
	return parts
end

local function teamOf(player)
	return if host and host.roles then host.roles.GetCombatTeam(player) else {}
end

-- ── Acceptance ───────────────────────────────────────────────────────────────────────────────────

local function reject(ctx, reason, detail)
	if ctx.fromPet then
		if isStudio then
			record(studioLog, { kind = "Rejected", row = ctx.row.id, actor = ctx.root.id, reason = reason, detail = detail, at = ctx.now }, 400)
		end
		return { kind = "PetRejected", reason = reason, detail = detail }
	end
	local player, state = ctx.player, ctx.state
	local payload = {
		sequence = ctx.request and ctx.request.sequence,
		token = state.token,
		reason = reason,
		kit = player:GetAttribute("BatKit"),
		revision = player:GetAttribute("BatRevision") or 0,
		slot = ctx.row.index,
		expiresAt = state.deadlines[ctx.row.index] or 0,
		lockExpiresAt = state.lockUntil,
		migrated = true,
		move = detail and {
			kind = detail.kind,
			requested = detail.requested,
			legal = detail.legal,
			reason = detail.reason,
			wall = detail.wall and detail.wall.position,
		} or nil,
	}
	host.fxRemote:FireClient(player, "CastRejected", payload)
	logEvent("CastRejected", payload)
	if isStudio then
		record(studioLog, { kind = "Rejected", row = ctx.row.id, actor = "avatar", reason = reason, detail = payload.move, at = ctx.now }, 400)
	end
	return { kind = "CastRejected", payload = payload }
end

local function runSpend(cast, ops, now)
	local factor = 1
	for _, op in ops or {} do
		if op.op == "spend" and not op.scale and not op.verb then -- `scale` is S01's (runWound), `verb` S09's (runSpendVerb)
			local stacks = Hooks.Take(cast.hooks, op.counter, now)
			factor *= 1 + stacks * (op.damagePerStack or 0)
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "spend", counter = op.counter, stacks = stacks, factor = 1 + stacks * (op.damagePerStack or 0) })
		end
	end
	return factor
end

-- Hook op "spend" with `verb` (S09 Frostveil, Heat theft; batch 2). At acceptance, before anything is committed to
-- clients: when `counter` holds `need` (default: the counter's max), the cast takes it and every damaging part of this
-- cast gains `verb` (a verb spec, for example { verb = "Freeze", duration = 1.6 } or a Burn field) beside its own verbs,
-- unless that part already carries the same verb. Gains come from the existing `gain` (onHit). The state rides to
-- clients as abilityKit.hook.empowered = { verb, counter, stacks, need } on the cast that spends, and every cast with
-- the op carries abilityKit.hook.charge = { counter, before, need }. Studio only: the player or Workspace attribute
-- named by `fixture` pins the counter to that value first (gate runs). Inert for any kit without a `verb` spend.
-- No hit or target cap: the verb applies to every enemy each part hits, in the caster's zone, as the part's own verbs do.
local function runSpendVerb(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "spend" and op.verb and not op.scale then
			local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
			local hooks = cast.hooks
			if isStudio and op.fixture then
				local pinned = tonumber(cast.owner:GetAttribute(op.fixture) or Workspace:GetAttribute(op.fixture))
				if pinned then
					Hooks.Take(hooks, op.counter, now)
					Hooks.Add(hooks, op.counter, pinned, rules[op.counter], now)
				end
			end
			local before = Hooks.Value(hooks, op.counter, now)
			local need = op.need or (rules[op.counter] and rules[op.counter].max) or 1
			setHook(cast, "charge", { counter = op.counter, before = before, need = need })
			if before >= need then
				local stacks = Hooks.Take(hooks, op.counter, now)
				for _, part in cast.parts do
					local has = false
					for _, v in part.verbs do
						if v.verb == op.verb.verb then
							has = true
							break
						end
					end
					if not has then
						table.insert(part.verbs, table.clone(op.verb))
					end
				end
				setHook(cast, "empowered", { verb = op.verb.verb, counter = op.counter, stacks = stacks, need = need })
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "spendVerb", counter = op.counter, stacks = stacks, verb = op.verb.verb })
				Hooks.Publish(hooks, now)
			end
		end
	end
end

-- Hook op "echo" with `window` (S15 Coilcrest, Showtime; batch 2 registry, proposal): the S13 echo held open for a
-- time. When `counter` has reached `need` at acceptance, take it and open a window of `window` s for this caster;
-- every cast this caster has accepted while the window is open (the opening cast included) repeats every damaging part
-- once, `delay` s later, for `share` of its damage (the second beam). Echo parts carry echo = true, as S13's do. The
-- window rides to clients as abilityKit.hook.showtime = { opened, startedAt, untilAt, delay } on each echoed cast.
-- `gain` ops with `notInWindow = true` add nothing while their counter's window is open, so the crest refills only
-- after the show ends. Studio fixture: player or Workspace attribute CrestFixture = "on" (every cast echoes and
-- opens or keeps a window) or "off" (no window, no echo), for gate runs. Inert for any kit whose echo op has no
-- `window` (S13 unchanged) and for gains without `notInWindow`. No hit or target cap.
local function showtimeFixture(player)
	if not isStudio then
		return nil
	end
	local value = (typeof(player) == "Instance" and player:GetAttribute("CrestFixture")) or Workspace:GetAttribute("CrestFixture")
	return if value == "on" or value == "off" then value else nil
end

local function showtimeWindow(hooks, counter, now)
	local window = hooks.windows and hooks.windows[counter]
	if window and now < window.untilAt then
		return window
	end
	return nil
end

local function runShowtime(cast, op, now, tailUntil)
	local hooks = cast.hooks
	local fixture = showtimeFixture(cast.owner)
	if fixture == "off" then
		return tailUntil
	end
	local window = showtimeWindow(hooks, op.counter, now)
	local opened = false
	if not window and (fixture == "on" or Hooks.Value(hooks, op.counter, now) >= (op.need or 1)) then
		local stacks = Hooks.Take(hooks, op.counter, now)
		window = { startedAt = now, untilAt = now + (op.window or 5) }
		hooks.windows = hooks.windows or {}
		hooks.windows[op.counter] = window
		opened = true
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "showtime", counter = op.counter, stacks = stacks, untilAt = window.untilAt })
		Hooks.Publish(hooks, now)
	end
	if not window then
		return tailUntil
	end
	local delay = op.delay or 0.3
	local count = #cast.parts
	for ordinal = 1, count do
		local copy = table.clone(cast.parts[ordinal])
		copy.index = count + ordinal
		copy.at += delay
		copy.endsAt += delay
		copy.share *= op.share or 0.5
		copy.echo = true
		table.insert(cast.parts, copy)
	end
	table.sort(cast.parts, function(a, b)
		return if a.at == b.at then a.index < b.index else a.at < b.at
	end)
	for ordinal, part in cast.parts do
		part.phase = if ordinal > 1 and cast.parts[ordinal - 1].at < part.at then ordinal else nil
	end
	tailUntil += delay
	cast.tailUntil = tailUntil
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "echo", counter = op.counter, window = true, opened = opened, delay = delay })
	setHook(cast, "showtime", { opened = opened, startedAt = window.startedAt, untilAt = window.untilAt, delay = delay })
	return tailUntil
end

-- Hook op "echo" (S13 Haildrum, Rhythm): when `counter` has reached `need`, take it and repeat every damaging
-- part once, `delay` s later, for `share` of its damage. Echo parts are later phases and carry echo = true.
-- Returns the cast's new tailUntil. Inert for any kit without an echo op.
local function runEcho(cast, ops, now, tailUntil)
	for _, op in ops or {} do
		if op.op == "echo" and op.window then
			tailUntil = runShowtime(cast, op, now, tailUntil) -- S15: the timed window variant
		elseif op.op == "echo" and Hooks.Value(cast.hooks, op.counter, now) >= (op.need or 1) then
			local stacks = Hooks.Take(cast.hooks, op.counter, now)
			local delay = op.delay or 0.5
			local count = #cast.parts
			for ordinal = 1, count do
				local copy = table.clone(cast.parts[ordinal])
				copy.index = count + ordinal
				copy.at += delay
				copy.endsAt += delay
				copy.share *= op.share or 0.5
				copy.echo = true
				table.insert(cast.parts, copy)
			end
			table.sort(cast.parts, function(a, b)
				return if a.at == b.at then a.index < b.index else a.at < b.at
			end)
			for ordinal, part in cast.parts do
				part.phase = if ordinal > 1 and cast.parts[ordinal - 1].at < part.at then ordinal else nil
			end
			tailUntil += delay
			cast.tailUntil = tailUntil
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "echo", counter = op.counter, stacks = stacks, delay = delay })
			Hooks.Publish(cast.hooks, now)
		end
	end
	return tailUntil
end

local function rephase(parts)
	table.sort(parts, function(a, b)
		return if a.at == b.at then a.index < b.index else a.at < b.at
	end)
	for ordinal, part in parts do
		part.phase = if ordinal > 1 and parts[ordinal - 1].at < part.at then ordinal else nil
	end
end

-- Hook op "absorb" (S08 Rivetclaw, Absorb; batch 1, proposal approved by the batch lead 30 Nov). Gain: damage the caster
-- takes heats a Hooks counter (kit hook.absorb.counter, max and lifetime from hook.counters: the plates cool `lifetime`
-- s after the last hit): the avatar's Humanoid health drop while its manual kit has hook.absorb, a team pet's PetHP<id>
-- drop while that pet's kit has it, `perHealth` x damage / max health per hit. Spend, as a row op at acceptance: at
-- heat >= `hot` the cast gains one rivet-burst part, a copy of its first part's footprint (without a sweep) striking
-- `delay` s after its last damaging part for `share` + `perHeat` x heat/100 of the cast's damage, and `vent` of the heat
-- is released. The heat and the burst ride to clients as abilityKit.hook.absorb. Studio fixtures pin the heat with the
-- player or Workspace attribute HeatFixture (0-100). Inert for any kit without an absorb op or hook.absorb, and while
-- the switch is off. Zone-scoped through the normal part query; no hit or target cap.
local function absorbHeat(cast, counter, now)
	if isStudio then
		local fixture = (cast.owner and cast.owner:GetAttribute("HeatFixture")) or Workspace:GetAttribute("HeatFixture")
		if type(fixture) == "number" then
			return math.clamp(fixture, 0, 100), true
		end
	end
	return Hooks.Value(cast.hooks, counter, now), false
end

local function runAbsorb(cast, ops, now, tailUntil)
	for _, op in ops or {} do
		if op.op == "absorb" and cast.parts[1] then
			local rule = (cast.kit.hook and cast.kit.hook.absorb) or {}
			local counter = op.counter or rule.counter or "Heat"
			local heat, fixed = absorbHeat(cast, counter, now)
			local info = { heat = heat, hot = heat >= (op.hot or 20) }
			if info.hot then
				local lastEnd = cast.contactAt
				for _, part in cast.parts do
					lastEnd = math.max(lastEnd, part.endsAt)
				end
				local fp = table.clone(cast.parts[1].footprint)
				fp.sweep = nil
				local at = lastEnd + (op.delay or 0.08)
				local share = (op.share or 0.2) + (op.perHeat or 0.3) * heat / 100
				local part = { index = #cast.parts + 1, footprint = fp, at = at, endsAt = at, share = share, verbs = {}, rivets = true }
				table.insert(cast.parts, part)
				rephase(cast.parts)
				info.part, info.at, info.share, info.footprint = part.index, at, share, Tokens.Describe(fp)
				tailUntil = math.max(tailUntil, at + (op.tail or 0.6))
				cast.tailUntil = tailUntil
				if not fixed then
					local stored = cast.hooks.counters[counter]
					if stored then
						stored.value = math.max(0, stored.value * (1 - (op.vent or 0.4)))
					end
					Hooks.Publish(cast.hooks, now)
				end
			end
			setHook(cast, "absorb", info) -- rides to clients as abilityKit.hook.absorb
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "absorb", heat = heat, hot = info.hot, part = info.part, at = info.at, share = info.share, fixed = fixed })
		end
	end
	return tailUntil
end

-- Hook op "foresight" (L12 Melonmind, Mega-mind; batch 3 registry, lead approved 1 Dec). Row op at acceptance:
--   { op = "foresight", radius = 40, ahead = 2.5, after = 1.5, pad = 0.25, maxWindow = 4 }
-- The caster reads the next enemy attack. Every enemy of the caster's current zone whose hull is within `radius` of the
-- caster is predicted when it is winding up now (an unresolved cast: predicted to its endAt) or its next attack is due
-- within `ahead` s (readyAt <= now + ahead: predicted to readyAt + `after`). With at least one prediction, the caster's
-- own team (its owner's avatar: PrismGuardUntil on the character; every combat-team pet: PetGuardUntil<species>) gets the
-- encounter's Guard until min(latest predicted end + `pad`, now + `maxWindow`), kept if a longer Guard is already set.
-- EnemyService reads those attributes when a beat lands (x0.70), so the team takes 30% less from the predicted attacks
-- (and from any other enemy hit inside the same window: there is no per-attack seam, recorded as built differently).
-- No prediction, no Guard. The prediction rides to clients as abilityKit.hook.foresight = { untilAt, enemies = { { id,
-- at, endAt, windup } } }. Deals no damage. Inert for any kit without the op; zone-scoped through Enemies.Candidates.
local function runForesight(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "foresight" and typeof(cast.owner) == "Instance" then
			local radius = op.radius or 40
			local ahead = op.ahead or 2.5
			local predicted = {}
			local latest = nil
			for _, enemy in Enemies.Candidates(cast.owner, cast.info.zone, cast.generations) do
				if enemy.hp > 0 and enemy.hull and Targeting.Distance(cast.origin, enemy.hull.CFrame, enemy.hull.Size) <= radius then
					local c = enemy.cast
					local at, endAt, windup
					if c and not c.resolved and type(c.endAt) == "number" and c.endAt > now then
						at, endAt, windup = c.impactAt or now, c.endAt, true
					elseif not (c and not c.resolved) and type(enemy.readyAt) == "number" and enemy.readyAt <= now + ahead then
						at = math.max(now, enemy.readyAt)
						endAt, windup = at + (op.after or 1.5), false
					end
					if endAt then
						table.insert(predicted, { id = enemy.id, at = at, endAt = endAt, windup = windup })
						latest = math.max(latest or endAt, endAt)
					end
				end
			end
			local info = { enemies = predicted }
			if latest then
				local untilAt = math.min(latest + (op.pad or 0.25), now + (op.maxWindow or 4))
				info.untilAt = untilAt
				local player = cast.owner
				local function extend(holder, key)
					holder:SetAttribute(key, math.max(holder:GetAttribute(key) or 0, untilAt))
				end
				if player.Character then
					extend(player.Character, "PrismGuardUntil")
				end
				for _, species in teamOf(player) do
					extend(player, "PetGuardUntil" .. species)
				end
			end
			setHook(cast, "foresight", info) -- rides to clients as abilityKit.hook.foresight
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "foresight", count = #predicted, untilAt = info.untilAt })
		end
	end
end

local absorbHealth = setmetatable({}, { __mode = "k" }) -- Humanoid -> last health seen

local function absorbGain(player, casterKey, kit, damage, maxHealth)
	local rule = kit and kit.hook and kit.hook.absorb
	if not rule or damage <= 0 or not maxHealth or maxHealth <= 0 or maxHealth == math.huge then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local hooks = Hooks.For(player, casterKey)
	local counter = rule.counter or "Heat"
	local value = Hooks.Add(hooks, counter, (rule.perHealth or 250) * damage / maxHealth, kit.hook.counters and kit.hook.counters[counter], now)
	Hooks.Publish(hooks, now)
	if isStudio then
		record(studioLog, { kind = "Absorb", caster = casterKey, damage = damage, value = value, at = now }, 400)
	end
end

local function watchAbsorbCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	absorbHealth[humanoid] = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		-- A drop from above MaxHealth is a reset (spawn or a max-health change), not damage.
		local before = math.min(absorbHealth[humanoid] or health, humanoid.MaxHealth)
		absorbHealth[humanoid] = health
		if health < before and Kits.Enabled() then
			local kitId = manualKitId(player)
			if Kits.IsMigrated(kitId) then
				absorbGain(player, "avatar", Kits.Get(kitId), before - health, humanoid.MaxHealth)
			end
		end
	end)
end

local function watchAbsorb(player)
	player.CharacterAdded:Connect(function(character)
		watchAbsorbCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchAbsorbCharacter, player, player.Character)
	end
	local last = {}
	for name, value in player:GetAttributes() do
		local species = string.match(name, "^PetHP(.+)$")
		if species then
			last[species] = value
		end
	end
	player.AttributeChanged:Connect(function(name)
		local species = string.match(name, "^PetHP(.+)$")
		if not species then
			return
		end
		local hp = player:GetAttribute(name)
		local before = last[species]
		last[species] = hp
		if type(hp) == "number" and type(before) == "number" and hp < before and Kits.Enabled() then
			absorbGain(player, species, Mechanics.PetKit(player, species), before - hp, player:GetAttribute("PetMaxHP" .. species) or Tuning.MaxHealth)
		end
	end)
end

-- Hook op "shadow" (S56 Longnight, Its shadow is alive; batch 3 registry, lead-approved 1 Dec): an always-on echo
-- from a second point. No counter: every cast of a row naming the op repeats each damaging part once, `delay` s
-- later (0 allowed: the copy lands with the original), for `share` of its damage, from the shadow point
--   S = casterFloor + right * side + aim * forward   (cast.direction frame; right is the caster's right).
-- `aim` places each copy: "toward" (default) moves a lane, fan or path start to S and turns it to face the original's
-- middle (lane midpoint, fan 0.5 radius; a path's points shift with it); discs and rings keep their centre.
-- "shift" moves the whole footprint by S - casterFloor. "stay" keeps the footprint where it was.
--   { op = "shadow", delay = 0.5, share = 0.5, side = -9, forward = -2, aim = "toward" | "shift" | "stay" }
-- One hop: only parts present before the op that are not themselves echoes (S13 echo, S15 showtime
-- or shadow copies) are copied, and the copies are never copied again. Copies carry echo = true, shadow = true and
-- source = the index they repeat, so `part = n` ops skip them. The copies ride to clients as
-- abilityKit.hook.shadow = { point, delay, aim, parts = { { index, source, footprint } } }. Zone-scoped through the
-- normal part query; no hit or target cap. Inert for any kit without the op.
local function shadowFootprint(fp, op, offset, point)
	local copy = Tokens.Describe(fp)
	local mode = op.aim or "toward"
	if mode == "stay" then
		return copy
	end
	if mode == "shift" or fp.kind == "path" then
		copy.origin += offset
		if copy.points then
			for i, p in copy.points do
				copy.points[i] = p + offset
			end
		end
		return copy
	end
	if fp.kind == "lane" or fp.kind == "fan" then
		local reach = if fp.kind == "lane" then (fp.length or 0) * 0.5 else (fp.radius or 0) * 0.5
		local middle = fp.origin + fp.direction * reach
		local start = Vector3.new(point.X, fp.origin.Y, point.Z)
		local toward = Vector3.new(middle.X - start.X, 0, middle.Z - start.Z)
		copy.origin = start
		if toward.Magnitude > 1e-3 then
			copy.direction = toward.Unit
		end
	end
	return copy
end

local function runShadow(cast, ops, now, tailUntil)
	for _, op in ops or {} do
		if op.op == "shadow" then
			local aim = cast.direction
			local right = Tokens.Right(aim)
			local base = cast.casterFloor or cast.origin
			local offset = right * (op.side or -9) + Vector3.new(aim.X, 0, aim.Z) * (op.forward or 0)
			local point = base + offset
			local delay = math.max(0, op.delay or 0.5)
			local count = #cast.parts
			local copies = {}
			for ordinal = 1, count do
				local source = cast.parts[ordinal]
				if not (source.echo or source.shadow) then
					local copy = table.clone(source)
					copy.source = source.index
					copy.index = count + ordinal
					copy.footprint = shadowFootprint(source.footprint, op, offset, point)
					copy.sweep = copy.footprint.sweep
					copy.at += delay
					copy.endsAt += delay
					copy.share *= op.share or 0.5
					copy.echo = true
					copy.shadow = true
					table.insert(copies, copy)
				end
			end
			for _, copy in copies do
				table.insert(cast.parts, copy)
			end
			rephase(cast.parts)
			local lastEnd = tailUntil
			for _, copy in copies do
				lastEnd = math.max(lastEnd, copy.endsAt + (cast.spec.tail or 0.5))
			end
			tailUntil = lastEnd
			cast.tailUntil = tailUntil
			local described = {}
			for _, copy in copies do
				table.insert(described, { index = copy.index, source = copy.source, footprint = copy.footprint })
			end
			setHook(cast, "shadow", { point = point, delay = delay, aim = op.aim or "toward", parts = described })
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "shadow", copies = #copies, delay = delay })
		end
	end
	return tailUntil
end

-- Hook op "markBonus" (S06 Fennecho, Radar sense; batch 1 registry, reused by S11 Fogglass; proposal):
--   { op = "markBonus", crit = true | factor = n, consume = bool?, shared = bool?, ping = { every, radius, lifetime }? }
-- While a cast carrying this op deals damage, an enemy that carries this caster's live Mark (one placed by this kit)
-- takes a guaranteed critical (`crit`) and/or `factor` times the hit; `consume` removes the Mark after that hit. With
-- `shared`, a Mark placed by the same species' other caster counts too (the avatar wearing the kit, or that species'
-- pet). `ping`: at a cast's acceptance, at most once every `every` s per caster, every enemy of the caster's current
-- zone within `radius` of the caster is Marked for `lifetime` s (a longer Mark it already carries is kept); the pinged
-- ids ride to clients as abilityKit.hook.ping. Hits on a Mark carry result.weakPoint = true. Inert for any kit without
-- the op (cast.markBonus stays nil). Zone-scoped: only the caster zone's candidates are pinged or damaged. No hit or
-- target cap.
-- Batch 2 addition `verb` (S37 Atlasback, Lift; registry op, owner S37): { op = "markBonus", factor, consume, shared,
-- verb = { verb = "Launch", height, duration } }. Every enemy a hit of this cast finds Marked (the bonus hit above) is
-- also given that enemy verb, once per hit, after the hitting part's own verbs (so it overrides a Push or Pull). It is
-- skipped for an enemy the hitting part already gives the same verb. Sent as its own CastVerb with markBonus = true.
-- Inert when `verb` is absent: cast.markBonusHits is never filled (S06 and S11 are unchanged).
local function markBonusMark(cast, enemy, now)
	local op = cast.markBonus
	local function live(state)
		local mark = state and state.marks[enemy.id]
		if mark and now < mark.expiresAt and mark.generation == enemy.generation
			and (op.anyKit or type(mark.data) ~= "table" or mark.data.kit == nil or mark.data.kit == cast.kitId)
		then
			return mark
		end
		return nil
	end
	local mark = live(cast.hooks)
	if mark then
		return mark, cast.hooks
	end
	if op.shared and typeof(cast.owner) == "Instance" then
		local other = if cast.fromPet then "avatar" else cast.kitId
		if other ~= cast.casterKey and (other ~= "avatar" or cast.owner:GetAttribute("BatKit") == cast.kitId) then
			local state = Hooks.For(cast.owner, other)
			mark = live(state)
			if mark then
				return mark, state
			end
		end
	end
	return nil, nil
end

-- Hook op "balance" (S33 Cairnshell, batch 3 registry, lead approved 1 Dec). Additive: only a kit whose hookOps
-- name `balance` reaches it.
--   { op = "balance", counter = "out", throw = n, catch = n, part = k?, guard = { duration, radius, every } }
-- `counter` counts the boulders off the stack: the kit rule's `max` (5) is the stack size and its `lifetime` returns
-- every stone that long after the last throw or catch, so stack = max - out and a fresh caster starts full. At
-- acceptance (runBalance): when the stack is full, the caster earns the encounter's Guard (Verbs.Guard: the avatar or
-- the casting pet, plus team pets within `radius`), granted at release; then `throw` boulders leave (out += throw).
-- At the contact of part `part` (every part when unset; runHookOps): `catch` boulders come home (out -= catch), and a
-- catch that fills the stack grants the Guard at once. At most one Guard per caster every `guard.every` (4) s, kept on
-- the caster's Hooks state. No damage change and no target cap. The stack sizes ride to clients as
-- abilityKit.hook.balance = { before, after, max, full }.
local function runBalance(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "balance" then
			local rule = (cast.kit.hook and cast.kit.hook.counters and cast.kit.hook.counters[op.counter]) or { max = 5 }
			local max = rule.max or 5
			local before = max - Hooks.Value(cast.hooks, op.counter, now)
			local after = before
			if (op.throw or 0) > 0 then
				after = max - Hooks.Add(cast.hooks, op.counter, op.throw, rule, now)
				Hooks.Publish(cast.hooks, now)
			end
			cast.balance = { op = op, full = before >= max }
			setHook(cast, "balance", { before = before, after = after, max = max, full = before >= max })
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "balance", phase = "throw", before = before, after = after, full = before >= max })
			return
		end
	end
end

local function runMarkBonus(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "markBonus" then
			cast.markBonus = op
			local ping = op.ping
			local hooks = cast.hooks
			if ping and now >= (hooks.nextPingAt or 0) then
				hooks.nextPingAt = now + (ping.every or 4)
				local lifetime = Verbs.Clamp("Mark", "lifetime", ping.lifetime or 2.5)
				local radius = ping.radius or 40
				local origin = cast.origin
				local ids = {}
				for _, enemy in Enemies.Candidates(cast.owner, cast.info.zone, cast.generations) do
					if enemy.hp > 0 and Targeting.Distance(origin, enemy.hull.CFrame, enemy.hull.Size) <= radius then
						local existing = hooks.marks[enemy.id]
						if not (existing and existing.generation == enemy.generation and existing.expiresAt >= now + lifetime) then
							Hooks.Mark(hooks, enemy, enemy.generation, { castId = cast.info.castId, kit = cast.kitId, ping = true }, lifetime, now)
						end
						table.insert(ids, enemy.id)
					end
				end
				setHook(cast, "ping", { at = now, origin = origin, radius = radius, lifetime = lifetime, enemies = ids })
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "markBonus", ping = #ids })
				Hooks.Publish(hooks, now)
			end
		end
	end
end

-- Hook op "crit" with `fromAbove` (S30 Macewing, Winged warrior; batch 2 registry, owner S30; proposal):
--   { op = "crit", fromAbove = true }
-- Hits from above crit. Every damaging part tagged `fromAbove = true` (on a MULTI part, or on the footprint of a
-- single-shape row or M1 beat) deals a guaranteed critical to every enemy it hits; the critical covers that part's hits
-- only (a later untagged part of the same cast rolls as usual). Results carry crit = true (Events.Hit) and
-- fromAbove = true. The tagged part indices ride to clients as abilityKit.hook.fromAbove = { parts = { ... } } so the
-- crit can be drawn on the strike. Inert for any kit without the op (cast.critAbove stays nil, and an untagged part
-- never reads it). Zone scope is the part's own query; no hit or target cap.
local function runCrit(cast, ops)
	for _, op in ops or {} do
		if op.op == "crit" and op.fromAbove then
			local tagged = {}
			for _, part in cast.parts do
				if part.fromAbove then
					table.insert(tagged, part.index)
				end
			end
			if #tagged > 0 then
				cast.critAbove = true
				setHook(cast, "fromAbove", { parts = tagged })
			end
			return
		end
	end
end

-- Hook op "lens" (S19 Snowlens, Focus; batch 2 registry, owner S19, approved by the batch lead 30 Nov, proposal
-- numbers). Additive and inert unless a kit names it:
--   { op = "lens", kind = "Lens", radius = 10, share = 0.35, lifetime = 10, plant = true?, strike = true?, part = n? }
-- One live lens per caster (Hooks.For: the avatar and each team pet keep their own).
-- Strike (unless strike = false): after each damaging part (a sweep at its end), when the caster's live lens, planted
--   by an earlier cast in the caster's current zone, lies inside that part's footprint, a focused beam strikes under
--   it: a D-S disc of `radius` at the lens floor point, part damage x `share`, every enemy inside. One strike per part
--   per lens; no hit or target cap.
-- Plant (unless plant = false): on the cast's last damaging part (the one that ends last; with `part = n`, that part),
--   after its strike, the previous lens is removed and a new one planted at the part's footprint centre (disc or ring
--   origin, fan origin + 0.55 radius along the aim, lane or path midpoint) for `lifetime` s, with the caster's zone. A
--   lens in another zone never strikes and is removed at the next plant.
-- Events (Mark CastVerb): a plant is a ground apply { ground, radius, echo = id, lens = true }; the replaced lens a
--   ground detonate { ground, echo = id, lens = true, skipped = true } (clients clear it); a strike a target
--   { phase = "strike", lens = id, radius } (no `ground`, so no sigil is redrawn) and per enemy hit
--   { phase = "detonate", lens = id, damage } (no `ground`).
-- Acceptance: abilityKit.hook.lens = { id?, at?, under = { part indices whose footprint holds the live lens }, next? }
--   (next = where this cast will plant), so clients aim the lens through the wind-up.
local function lensCentre(fp)
	local dir = flat(fp.direction or -Vector3.zAxis)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else -Vector3.zAxis
	if fp.kind == "fan" then
		return fp.origin + dir * ((fp.radius or 24) * 0.55)
	elseif fp.kind == "lane" or fp.kind == "path" then
		return fp.origin + dir * ((fp.length or 0) * 0.5)
	end
	return fp.origin
end

local function lensPlantPart(cast, op)
	if op.part ~= nil then
		for _, part in cast.parts do
			if part.index == op.part then
				return part
			end
		end
		return nil
	end
	local best
	for _, part in cast.parts do
		if not best or (part.endsAt or part.at) >= (best.endsAt or best.at) then
			best = part
		end
	end
	return best
end

local function liveLens(cast, op, now)
	local live = Hooks.Planted(cast.hooks, op.kind or "Lens", now)
	return live[#live]
end

local function runLensAccept(cast, ops, now)
	for _, op in ops or {} do
		if op.op == "lens" then
			local info = { under = {} }
			local lens = liveLens(cast, op, now)
			if lens and lens.zone == cast.info.zone and op.strike ~= false then
				info.id, info.at = lens.id, lens.position
				for _, part in cast.parts do
					if (op.part == nil or op.part == part.index) and Tokens.Contains(part.footprint, lens.position, 0) then
						table.insert(info.under, part.index)
					end
				end
			end
			if op.plant ~= false then
				local part = lensPlantPart(cast, op)
				info.next = part and lensCentre(part.footprint) or nil
			end
			setHook(cast, "lens", info) -- rides to clients as abilityKit.hook.lens
			return
		end
	end
end

-- Hook op "airtime" (S26 Zephyroo, Airtime; batch 3, approved by the batch 3 lead): every move ends in a hop, and a
-- move cast while the caster is still in the air gains a downward shock ring. Each cast whose row (or M1 beat) carries
-- { op = "airtime", window, ring? } sets the caster's hop: airUntil = its last damaging part + `window` (kept on the
-- caster's Hooks state, so PlayerRemoving's Hooks.Clear drops it). A cast accepted while now <= the previous airUntil is
-- "in the air": if its op has `ring = { token, scale?, share }`, one extra damaging part is added, a `ring.token` disc at
-- the caster's floor at acceptance, landing with the cast's first damaging part (ordered after it, so parts[1] and the
-- release endpoint are unchanged), for `share` of the cast's damage. No verb, no hit or target cap, zone scoped through
-- contact(). The result rides to clients as abilityKit.hook.airtime = { air, part?, at?, footprint? }. Returns the cast's
-- new tailUntil. Inert for any kit without an airtime op.
local function runAirtime(cast, ops, now, tailUntil, params)
	for _, op in ops or {} do
		if op.op == "airtime" and cast.parts[1] then
			local state = cast.hooks
			local air = state.airUntil ~= nil and now <= state.airUntil
			local info = { air = air }
			if air and op.ring then
				local fp = Footprints.Place({ token = op.ring.token or "D-S", scale = op.ring.scale }, { caster = cast.casterFloor }, cast.direction, nil, params)
				local at = cast.parts[1].at
				local part = { index = #cast.parts + 1, footprint = fp, at = at, endsAt = at, share = op.ring.share or 0.3, verbs = {}, airtime = true }
				table.insert(cast.parts, part)
				rephase(cast.parts)
				info.part, info.at, info.share, info.footprint = part.index, at, part.share, Tokens.Describe(fp)
				tailUntil = math.max(tailUntil, at + (op.ring.tail or 0.6))
				cast.tailUntil = tailUntil
			end
			local lastEnd = cast.contactAt
			for _, part in cast.parts do
				lastEnd = math.max(lastEnd, part.endsAt)
			end
			state.airUntil = lastEnd + (op.window or 0.8)
			setHook(cast, "airtime", info) -- rides to clients as abilityKit.hook.airtime
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "airtime", air = air, part = info.part, at = info.at, airUntil = state.airUntil })
		end
	end
	return tailUntil
end

-- ctx = { player, state, request?, row, kit, root (avatar HRP or pet record), now, fromPet, petTarget?,
--         aim? (Studio: forced horizontal direction), ignoreCooldown? (Studio fixtures) }
-- Hook op "spend" with `scale` (S01 Springback, Wound up; batch 1, lead-approved 30 Nov). At acceptance, before
-- anything is committed to clients: when `counter` holds `need` (default: the counter's max), the cast takes it and
-- every placed footprint part is scaled by `scale` (radius, width, length, inner, outer; MULTI centres and the caster's
-- movement are kept; lanes re-clip at walls). Damage is held. With it, `gain` takes `at = "accept"`: it adds once per
-- cast at acceptance (not per damaging part), and `unlessSpent` skips the cast that spent. The state rides to clients
-- as abilityKit.hook.wind = { counter, before, count, need, spent, scale }. Studio fixtures may pin the counter with the
-- player or Workspace attribute WindFixture = n (gate runs). Inert for any kit without these ops. No hit or target cap.
-- `clip` on a lane spec (S01's M1 finisher, the S35 G14 ruling): the placed lane is cut to that length.
local function clipLanes(fp, spec, reachBonus)
	if not spec then
		return
	end
	if fp.kind == "multi" then
		for index, part in fp.parts do
			clipLanes(part, spec.parts and spec.parts[index], reachBonus)
		end
		return
	end
	local extra = if not spec.anchor or spec.anchor == "caster" then reachBonus or 0 else 0
	if spec.clip and fp.length then
		fp.length = math.min(fp.length, spec.clip + extra)
		if fp.clippedFrom then
			fp.clippedFrom = math.min(fp.clippedFrom, spec.clip + extra)
		end
	end
end

-- Hook op "gain" with `at = "idle"` (S39 Jadestance, Stances; batch 2). The counter grows by `rate` per second (default
-- 1) while this caster has no migrated cast running: from the last damaging instant of its previous cast that named the
-- op to this acceptance, added lazily here, before any `spend` reads the counter. The first cast after the caster's hook
-- state is created gains nothing; the counter's max caps the gain. The state rides to clients as abilityKit.hook.chi =
-- { counter, before, gained, count, need, max, rate, spent, scale, reachOnly, idleFrom }: idleFrom is this cast's last
-- damaging instant (server time), so a client can draw the stance building from it. Studio fixtures may pin the
-- counter with the player or Workspace attribute ChiFixture = n (gate runs) in place of the idle gain.
-- `spend` + `scale` takes `reachOnly = true` (S39, "full chi doubles the next strike's reach"): lane lengths, radii and
-- the caster-relative offsets of placed shapes (MULTI parts, target points) scale; lane and path widths are kept.
-- Inert for any kit without these ops. No hit or target cap.
local function scaleFootprint(fp, s, params, centre)
	if fp.kind == "multi" then
		for _, part in fp.parts do
			scaleFootprint(part, s, params, centre)
		end
		return fp
	end
	for _, key in { "width", "radius", "inner", "outer" } do
		if fp[key] and not (centre and key == "width") then
			fp[key] *= s
		end
	end
	if centre then -- reachOnly: a shape placed away from the caster moves out with its reach
		local offset = fp.origin - centre
		local across = Vector3.new(offset.X, 0, offset.Z)
		if across.Magnitude > 0.05 then
			fp.origin = Geometry.Floor(fp.origin + across * (s - 1) + UP * 3, params)
		end
	end
	if fp.length then
		local full = (fp.clippedFrom or fp.length) * s
		fp.length, fp.clippedFrom = full, nil
		if fp.kind == "lane" then
			local wall = Workspace:Raycast(fp.origin + UP * Tokens.SLAB_LIFT, fp.direction * full, params)
			if wall then
				fp.clippedFrom = full
				fp.length = math.max(0.5, wall.Distance)
			end
		end
	end
	fp.hookScale = s
	return fp
end

local function windFixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("WindFixture")
	if value == nil then
		value = Workspace:GetAttribute("WindFixture")
	end
	return tonumber(value)
end

local function chiFixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("ChiFixture")
	if value == nil then
		value = Workspace:GetAttribute("ChiFixture")
	end
	return tonumber(value)
end

local function runWound(player, casterKey, kit, spec, now)
	local ops = spec.hookOps
	if not ops then
		return nil
	end
	local rules = (kit.hook and kit.hook.counters) or {}
	local hooks, state, changed = nil, nil, false
	local idle = nil -- S39 gain at = "idle": the stance held since this caster's last cast
	for _, op in ops do
		if op.op == "gain" and op.at == "idle" then
			hooks = hooks or Hooks.For(player, casterKey)
			local rule = rules[op.counter]
			local before = Hooks.Value(hooks, op.counter, now)
			local gained = 0
			local fixture = chiFixture(player)
			if fixture then
				Hooks.Take(hooks, op.counter, now)
				gained = Hooks.Add(hooks, op.counter, fixture, rule, now) - before
			else
				hooks.idleFrom = hooks.idleFrom or {}
				local from = hooks.idleFrom[op.counter]
				if from and now > from then
					gained = Hooks.Add(hooks, op.counter, (op.rate or 1) * (now - from), rule, now) - before
				end
			end
			idle = { counter = op.counter, before = before, gained = gained, rate = op.rate or 1, max = rule and rule.max }
			changed = changed or gained ~= 0
		end
	end
	for _, op in ops do
		if op.op == "spend" and op.scale then
			hooks = hooks or Hooks.For(player, casterKey)
			local fixture = windFixture(player)
			if fixture then
				Hooks.Take(hooks, op.counter, now)
				Hooks.Add(hooks, op.counter, fixture, rules[op.counter], now)
			end
			local before = Hooks.Value(hooks, op.counter, now)
			local need = op.need or (rules[op.counter] and rules[op.counter].max) or 1
			state = { counter = op.counter, before = before, need = need, spent = false, scale = 1, reachOnly = op.reachOnly == true }
			if before >= need then
				Hooks.Take(hooks, op.counter, now)
				state.spent, state.scale = true, op.scale
				changed = true
			end
		end
	end
	for _, op in ops do
		if op.op == "gain" and op.at == "accept" and not (op.unlessSpent and state and state.spent) then
			hooks = hooks or Hooks.For(player, casterKey)
			local before = Hooks.Value(hooks, op.counter, now)
			Hooks.Add(hooks, op.counter, op.amount or 1, rules[op.counter], now)
			state = state or { counter = op.counter, before = before, need = (rules[op.counter] and rules[op.counter].max) or 1, spent = false, scale = 1 }
			changed = true
		end
	end
	if idle then
		state = state or { counter = idle.counter, before = idle.before, need = idle.max or 1, spent = false, scale = 1 }
		state.idle = idle
	end
	if state then
		state.count = Hooks.Value(hooks, state.counter, now)
	end
	if changed then
		Hooks.Publish(hooks, now)
	end
	return state
end

-- Hook op "grow" with kit hook.taken (S49 Wrathjaw, Rage; batch 2). Gain at "taken": damage the caster takes adds
-- `perHealth` x damage / max health to the counter hook.taken.counter (max and lifetime from hook.counters): the avatar's
-- Humanoid health drop while its manual kit has hook.taken, a team pet's PetHP<id> drop while that pet's kit has it (S08
-- absorb's listener pattern, own listeners). Damage dealt gains through the existing per-part `gain onHit`. Grow, as a
-- row op at acceptance (nothing is spent): every placed footprint part is scaled by 1 + (`max` - 1) x value / the
-- counter's max (scaleFootprint: radius, width, length, inner, outer; MULTI centres and the caster's movement kept; lanes
-- re-clip at walls). Damage is held. The state rides to clients as abilityKit.hook.rage = { counter, value, fraction,
-- scale, fixed }. Studio fixtures pin the meter with the player or Workspace attribute RageFixture (0 to the counter's
-- max). Inert for any kit without hook.taken or a grow op, and while the switch is off. No hit or target cap.
local function rageFixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("RageFixture")
	if value == nil then
		value = Workspace:GetAttribute("RageFixture")
	end
	return tonumber(value)
end

local function runGrow(player, casterKey, kit, spec, now)
	for _, op in spec.hookOps or {} do
		if op.op == "grow" then
			local hook = kit.hook or {}
			local counter = op.counter or (hook.taken and hook.taken.counter) or "Rage"
			local rule = hook.counters and hook.counters[counter]
			local cap = (rule and rule.max) or 100
			local value, fixed = Hooks.Value(Hooks.For(player, casterKey), counter, now), false
			local fixture = rageFixture(player)
			if fixture then
				value, fixed = math.clamp(fixture, 0, cap), true
			end
			local fraction = math.clamp(value / math.max(cap, 1e-6), 0, 1)
			return { counter = counter, value = value, fraction = fraction, scale = 1 + ((op.max or 2) - 1) * fraction, fixed = fixed }
		end
	end
	return nil
end

local takenHealth = setmetatable({}, { __mode = "k" }) -- Humanoid -> last health seen (hook.taken)

-- Ops/ taken seam (README at the loader): one call per op name the caster's kit names anywhere (rows, M1 beats,
-- variants; the first entry of each name) whose module has `taken`. Inert while no module has one.
local takenOps = setmetatable({}, { __mode = "k" }) -- kit -> its op entries with a taken seam

local function opsTaken(player, casterKey, kit, damage)
	if next(opTaken) == nil or not kit then
		return
	end
	local list = takenOps[kit]
	if not list then
		list = {}
		local seen = {}
		local function scan(ops)
			for _, op in ops or {} do
				if opTaken[op.op] and not seen[op.op] then
					seen[op.op] = true
					table.insert(list, op)
				end
			end
		end
		for index = 1, 5 do
			local row = kit.bySlot and kit.bySlot[index]
			if row then
				scan(row.hookOps)
				for _, beat in row.beats or {} do
					scan(beat.hookOps)
				end
			end
		end
		for _, row in kit.variants or {} do
			scan(row.hookOps)
		end
		takenOps[kit] = list
	end
	local now = Workspace:GetServerTimeNow()
	for _, op in list do
		Ops[op.op].taken(opCtx, player, casterKey, kit, op, damage, now)
	end
end

local function takenGain(player, casterKey, kit, damage, maxHealth)
	local rule = kit and kit.hook and kit.hook.taken
	if not rule or damage <= 0 or not maxHealth or maxHealth <= 0 or maxHealth == math.huge then
		return
	end
	local now = Workspace:GetServerTimeNow()
	local hooks = Hooks.For(player, casterKey)
	local counter = rule.counter or "Rage"
	local value = Hooks.Add(hooks, counter, (rule.perHealth or 150) * damage / maxHealth, kit.hook.counters and kit.hook.counters[counter], now)
	Hooks.Publish(hooks, now)
	if isStudio then
		record(studioLog, { kind = "Taken", caster = casterKey, damage = damage, value = value, at = now }, 400)
	end
end

local function watchTakenCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	takenHealth[humanoid] = humanoid.Health
	humanoid.HealthChanged:Connect(function(health)
		-- A drop from above MaxHealth is a reset (spawn or a max-health change), not damage.
		local before = math.min(takenHealth[humanoid] or health, humanoid.MaxHealth)
		takenHealth[humanoid] = health
		if health < before and Kits.Enabled() then
			local kitId = manualKitId(player)
			if Kits.IsMigrated(kitId) then
				takenGain(player, "avatar", Kits.Get(kitId), before - health, humanoid.MaxHealth)
				opsTaken(player, "avatar", Kits.Get(kitId), before - health) -- Ops/ taken seam (README)
			end
		end
	end)
end

local function watchTaken(player)
	player.CharacterAdded:Connect(function(character)
		watchTakenCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchTakenCharacter, player, player.Character)
	end
	local last = {}
	for name, value in player:GetAttributes() do
		local species = string.match(name, "^PetHP(.+)$")
		if species then
			last[species] = value
		end
	end
	player.AttributeChanged:Connect(function(name)
		local species = string.match(name, "^PetHP(.+)$")
		if not species then
			return
		end
		local hp = player:GetAttribute(name)
		local before = last[species]
		last[species] = hp
		if type(hp) == "number" and type(before) == "number" and hp < before and Kits.Enabled() then
			takenGain(player, species, Mechanics.PetKit(player, species), before - hp, player:GetAttribute("PetMaxHP" .. species) or Tuning.MaxHealth)
			opsTaken(player, species, Mechanics.PetKit(player, species), before - hp) -- Ops/ taken seam (README)
		end
	end)
end

-- Hook op "stretch" (S14 Skyrush, Stretch; batch 2, lead-approved 30 Nov). At acceptance, after S01's wound scale and
-- before anything is committed to clients, the cast takes a stretch amount h in [0, 1] and every placed footprint part
-- is scaled by 1 + (max - 1) * h through scaleFootprint (radius, width, length, inner, outer; MULTI centres and the
-- caster's movement are kept; lanes re-clip at walls).
--   from = "hold" (default): h = the manual RequestCast's `hold` field (seconds the key was held, sent by
--     BatCombatController on release), clamped to [0, op.hold] and divided by op.hold. An autonomous pet cast has no
--     input and uses op.pet (a fraction). A missing or non-finite field reads as 0.
--   from = "target": h = (target distance / row reach - 0.5) / 0.5, clamped to [0, 1]; no target reads as 0.
-- Studio fixtures may pin h with the player or Workspace attribute StretchFixture = 0..1 (gate runs). Damage is held.
-- The state rides to clients as abilityKit.hook.stretch = { hold, scale, from }. Inert for any kit without the op.
-- No hit or target cap.
local function stretchFixture(player)
	if not isStudio then
		return nil
	end
	local value = player:GetAttribute("StretchFixture")
	if value == nil then
		value = Workspace:GetAttribute("StretchFixture")
	end
	value = tonumber(value)
	return if value and value == value then math.clamp(value, 0, 1) else nil
end

local function runStretch(ctx, spec, target, position, reach)
	local ops = spec.hookOps
	if not ops then
		return nil
	end
	for _, op in ops do
		if op.op == "stretch" then
			local from = if op.from == "target" then "target" else "hold"
			local h = stretchFixture(ctx.player)
			if h == nil then
				if from == "target" then
					h = 0
					if target and target.hull and (reach or 0) > 0 then
						local distance = Targeting.Distance(position, target.hull.CFrame, target.hull.Size)
						h = (distance / reach - 0.5) / 0.5
					end
				elseif ctx.fromPet then
					h = tonumber(op.pet) or 0
				else
					local held = ctx.request and ctx.request.hold
					local cap = math.max(0.05, tonumber(op.hold) or 1)
					h = if type(held) == "number" and held == held and math.abs(held) < math.huge then math.clamp(held, 0, cap) / cap else 0
				end
			end
			h = math.clamp(if h == h then h else 0, 0, 1)
			return { hold = h, scale = 1 + ((tonumber(op.max) or 1.3) - 1) * h, from = from }
		end
	end
	return nil
end

-- Ops/ accept seam (README at the loader): every op entry of the row whose module has `accept`, in hookOps order.
local function opsAccept(cast, ops, now, tailUntil)
	for _, op in ops or {} do
		local m = Ops[op.op]
		if m and m.accept then
			local t = m.accept(opCtx, cast, op, now, tailUntil)
			if type(t) == "number" then
				tailUntil = t
				cast.tailUntil = t
			end
		end
	end
	return tailUntil
end

local function accept(ctx)
	local player, state, row, kit, now = ctx.player, ctx.state, ctx.row, ctx.kit, ctx.now
	local fromPet = ctx.fromPet == true
	local root = ctx.root
	local casterKey = if fromPet then root.id else "avatar"
	local bodySpecies = if fromPet then root.id else player:GetAttribute("BatKit")

	-- M1 string: pick the beat, keep the previous state in case validation rejects the press.
	local combo = comboFor(player, casterKey)
	local prior = { beat = combo.beat, rowId = combo.rowId }
	local beatIndex, gap
	if row.beats then
		beatIndex, gap = Combos.Next(combo, row, now)
	end
	local spec = Combos.Resolve(row, beatIndex)
	local timing = Tempo.Resolve(spec, row.slot, row.tempo)
	local params = Geometry.SolidParams()

	local position = root.Position
	local casterFloor = Geometry.Floor(position + UP * 0.25, params)
	local enemies = Enemies.Candidates(player, state.zone)
	local generations = {}
	for _, enemy in enemies do
		generations[enemy.id] = enemy.generation
	end
	local reachBonus = if fromPet then root.reachBonus or 0 else 0
	local reach = (spec.reach or row.reach) + reachBonus
	local target = ctx.petTarget
	if not target or target.hp <= 0 or Targeting.Distance(position, target.hull.CFrame, target.hull.Size) > reach + Targeting.HoldMargin then
		target = chooseTarget(position, enemies, reach)
	end
	local facing = Geometry.Facing(root.CFrame.LookVector, -Vector3.zAxis)
	local direction = if target then Geometry.Facing(target.hull.Position - position, facing) else facing
	if isStudio and typeof(ctx.aim) == "Vector3" then
		direction = Geometry.Facing(ctx.aim, facing)
	end

	-- Caster movement: planned and validated before anything is committed.
	local move
	local mirrorExit = nil
	if spec.movement then
		-- L13 mirror exit: a blink toward a live mirror, through Movement.Plan's own validation; else the row's blink.
		local exitMirror = Ops.mirror.exitFor(spec, player, casterKey, casterFloor, target, state.zone, now)
		if exitMirror then
			local toMirror = flat(exitMirror.position - casterFloor)
			local planSpec = table.clone(spec.movement)
			planSpec.distance = toMirror.Magnitude
			planSpec.behind = 0
			local planned = Movement.Plan(planSpec, {
				from = casterFloor,
				direction = toMirror.Unit,
				target = nil,
				params = params,
				radius = if fromPet then PET_MOVE_RADIUS else Movement.AVATAR_RADIUS,
			})
			if planned.ok and flat(planned.to - exitMirror.position).Magnitude <= Ops.mirror.GAP then
				move, mirrorExit, direction = planned, exitMirror, toMirror.Unit
			end
		end
		move = move or Movement.Plan(spec.movement, {
			from = casterFloor,
			direction = direction,
			target = target,
			params = params,
			radius = if fromPet then PET_MOVE_RADIUS else Movement.AVATAR_RADIUS,
		})
		if not move.ok then
			combo.beat, combo.rowId = prior.beat, prior.rowId
			return reject(ctx, "moveBlocked", move)
		end
	end
	-- S42 fold: a cast on a live meridian crosses along it (a Blink planned through Movement.Plan) and is placed from
	-- the fold point. nil for every kit without a `cross` fold op.
	local fold = Ops.fold.cross(spec, player, casterKey, casterFloor, ctx.petTarget, enemies, state.zone, reach, direction, params, fromPet, now)
	if fold then
		position = position + (fold.move.to - casterFloor) -- the cast originates at the fold point; the avatar keeps its lift
		move, target, direction, casterFloor = fold.move, fold.target, fold.direction, fold.move.to
	end

	-- Footprint, resolved once and published (law 10).
	local blind = math.max(0, reach - Tokens.Reach(spec.footprint))
	local anchors = { caster = casterFloor }
	anchors.target = Footprints.AimPoint(casterFloor, direction, target, reach, blind, params)
	if isStudio and typeof(ctx.at) == "Vector3" then
		anchors.target = Geometry.Floor(ctx.at + UP * 3, params) -- Studio fixtures may pin the target point
	end
	if move then
		anchors.moveEnd = move.to
	end
	local route = if move then { move.from, move.to } else nil
	if spec.footprint.token == "PATH" and not route then
		route = { casterFloor, Geometry.Floor(casterFloor + direction * reach + UP * 3, params) }
	end
	local footprint = Footprints.Place(spec.footprint, anchors, direction, route, params, reachBonus)
	clipLanes(footprint, spec.footprint, reachBonus)
	local wound = runWound(player, casterKey, kit, spec, now) -- S01 Wound up: may double the footprint
	if wound and wound.spent then
		scaleFootprint(footprint, wound.scale, params, if wound.reachOnly then casterFloor else nil)
	end
	local rage = runGrow(player, casterKey, kit, spec, now) -- S49 Rage: grows the footprint with the meter
	if rage and rage.scale > 1.0001 then
		scaleFootprint(footprint, rage.scale, params)
	end
	local stretch = runStretch(ctx, spec, target, position, reach) -- S14 Stretch: nil for every kit without the op
	if stretch and stretch.scale ~= 1 then
		scaleFootprint(footprint, stretch.scale, params)
	end

	-- Timeline.
	local windupAt = now
	local releaseAt = now + timing.windup
	local contactAt = releaseAt + (spec.travel or 0)
	local moveStart, moveFinish
	if move then
		moveStart = math.max(now, releaseAt + move.startOffset)
		moveFinish = moveStart + move.duration
		contactAt = moveFinish + (spec.travel or 0)
	end
	local parts = buildParts(spec, footprint, contactAt)
	local lastDamage = contactAt
	for _, part in parts do
		lastDamage = math.max(lastDamage, part.endsAt)
	end
	local tailUntil = lastDamage + (spec.tail or 0.5)
	if wound and wound.idle then -- S39 gain at = "idle": the stance builds again from this cast's last damaging instant
		local idleHooks = Hooks.For(player, casterKey)
		idleHooks.idleFrom = idleHooks.idleFrom or {}
		local counter = wound.idle.counter
		idleHooks.idleFrom[counter] = math.max(idleHooks.idleFrom[counter] or lastDamage, lastDamage)
		wound.idle.idleFrom = idleHooks.idleFrom[counter]
	end

	-- Damage: today's formula (PetCombatManager accept) with the row multiplier, tempo and slot factor.
	local level = player:GetAttribute(if fromPet then "PetLevel" .. root.id else "BatLevel") or 1
	local power = player:GetAttribute("BatPower") or 0
	local coefficient = if bodySpecies and Starters.ById[bodySpecies] then Starters.Coefficient(bodySpecies, level) else 1
	local soloPlayer = not fromPet and (player:GetAttribute("BatRole") ~= "Primary" or player:GetAttribute("PetDown" .. tostring(bodySpecies)))
	local unit = (3 + power / 90) * coefficient * (player:GetAttribute("BatDamageMultiplier") or 1)
		* (if soloPlayer then SOLO_DAMAGE else 1)

	-- Cooldowns are consumed at acceptance, as on the legacy path.
	local modifier = if row.slot == "M1" then 1 else math.max(0.35, player:GetAttribute("BatCooldownMultiplier") or 1)
	local expiry = now + timing.cooldown * modifier
	if not ctx.ignoreCooldown then
		if fromPet then
			state.petDeadlines[row.id] = expiry
			host.roles.SetCooldown(player, "pet:" .. row.id, expiry)
		else
			state.deadlines[row.index] = expiry
			state.lockUntil = now + SHARED_LOCK
			Lane.PlayerCast(state, now) -- team pets hold their specials briefly so the owner's hit reads first
			host.roles.SetCooldown(player, row.id, expiry, state.lockUntil)
			player:SetAttribute("BatCooldown" .. row.index, expiry)
			player:SetAttribute("BatSharedLock", state.lockUntil)
		end
	end
	if fromPet then
		root.readyAt = math.max(now + timing.windup, moveFinish or 0) + Tuning.PetRecovery
	end
	if beatIndex then
		Combos.Commit(combo, contactAt)
	end

	local castId, serial = host.nextCastId()
	local teamSlot = if fromPet then (player:GetAttribute("PetTeamSlot" .. root.id) or 0) else 0
	local aimPoint = anchors.target
	local audience = Enemies.CastAudience(player, state.zone)
	-- `kit` is the casting body's species ID on every cast, as on the legacy path: BatKit for the avatar,
	-- the pet's own ID for a pet. For a real migrated species it equals kit.id; only the Studio fixture
	-- (T00 worn by another body) differs, and abilityKit.kitId carries "T00" then.
	local speciesId = if type(bodySpecies) == "string" and bodySpecies ~= "" then bodySpecies else kit.id
	local info = {
		castId = castId,
		ownerId = player.UserId,
		zone = state.zone,
		zoneGeneration = state.zoneGeneration,
		lifeGeneration = state.lifeGeneration,
		kit = speciesId,
		level = level,
		action = row.id,
		slot = row.index,
		solo = true,
		actor = if fromPet then Starters.Get(root.id).Key else "Player",
		acceptedAt = now,
		releaseAt = releaseAt,
		aim = aimPoint,
		targetId = if target then target.id else nil,
		targetGeneration = if target then target.generation else nil,
		origin = position,
		migrated = true,
	}
	local cast = {
		info = info,
		owner = player,
		token = state.token,
		row = row,
		spec = spec,
		kitId = kit.id,
		kit = kit,
		fromPet = fromPet,
		pet = if fromPet then root else nil,
		casterKey = casterKey,
		bodySpecies = bodySpecies,
		serial = serial,
		unit = unit,
		damage = unit * timing.damage,
		timing = timing,
		generations = generations,
		audience = audience,
		applications = {},
		criticals = {},
		target = target,
		origin = position,
		casterFloor = casterFloor,
		direction = direction,
		releaseAt = releaseAt,
		contactAt = contactAt,
		tailUntil = tailUntil,
		footprint = footprint,
		parts = parts,
		nextPart = 1,
		running = {}, -- sweeping fronts and chains still damaging
		results = {},
		hits = {},
		verbLog = {},
		hooks = Hooks.For(player, casterKey),
		beat = beatIndex,
		comboGap = gap,
		released = false,
		hook = {}, -- per-cast hook state for clients (abilityKit.hook), filled by ops through setHook
	}
	tailUntil = opsAccept(cast, spec.hookOps, now, tailUntil) -- Ops/ accept seam (README): before runSpend; inert without one
	cast.damage *= runSpend(cast, spec.hookOps, now)
	runSpendVerb(cast, spec.hookOps, now) -- S09 spend + verb: nil change for every kit without the op
	if wound and wound.idle then
		local idle = wound.idle
		setHook(cast, "chi", { -- S39: rides to clients as abilityKit.hook.chi
			counter = idle.counter, before = idle.before, gained = idle.gained, count = wound.count, need = wound.need,
			max = idle.max, rate = idle.rate, spent = wound.spent, scale = wound.scale, reachOnly = wound.reachOnly,
			idleFrom = idle.idleFrom,
		})
	end
	if wound then
		setHook(cast, "wind", wound) -- rides to clients as abilityKit.hook.wind
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "wound", before = wound.before, count = wound.count, spent = wound.spent, scale = wound.scale })
	end
	if stretch then
		setHook(cast, "stretch", stretch) -- rides to clients as abilityKit.hook.stretch
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "stretch", hold = stretch.hold, scale = stretch.scale, from = stretch.from })
	end
	tailUntil = runAbsorb(cast, spec.hookOps, now, tailUntil)
	runForesight(cast, spec.hookOps, now) -- L12 foresight: nil for every kit without the op
	cast.fullDamage = cast.damage -- committed at acceptance; every part takes its share of this
	tailUntil = runEcho(cast, spec.hookOps, now, tailUntil)
	tailUntil = runShadow(cast, spec.hookOps, now, tailUntil) -- S56 shadow: inert for every kit without the op
	runMarkBonus(cast, spec.hookOps, now) -- S06 markBonus: nil for every kit without the op
	runCrit(cast, spec.hookOps) -- S30 crit fromAbove: nil for every kit without the op
	if rage then
		setHook(cast, "rage", rage) -- rides to clients as abilityKit.hook.rage
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "grow", value = rage.value, fraction = rage.fraction, scale = rage.scale, fixed = rage.fixed })
	end
	runLensAccept(cast, spec.hookOps, now) -- S19 lens: abilityKit.hook.lens; nothing for kits without the op
	Ops.stage.run(cast, spec.hookOps, now) -- batch 3 S16 stage: nil for every kit without the op
	runBalance(cast, spec.hookOps, now) -- S33 balance: nil for every kit without the op
	Ops.charm.run(cast, spec.hookOps) -- S51 charm (batch 3): abilityKit.hook.charm; nothing for kits without the op
	Ops.orbit.run(cast, spec.hookOps, now) -- S52 orbit: plants nothing for every kit without the op
	tailUntil = runAirtime(cast, spec.hookOps, now, tailUntil, params) -- S26 airtime: inert without the op

	local moveInfo
	if move then
		local immuneUntil = if move.immune then moveStart + (move.immuneFor or move.duration) else nil
		moveInfo = Events.CasterMove({
			castId = castId,
			ownerId = player.UserId,
			actor = if fromPet then "pet" else "avatar",
			species = bodySpecies,
			kind = move.kind,
			from = move.from,
			to = move.to,
			start = moveStart,
			finish = moveFinish,
			height = move.height,
			immuneUntil = immuneUntil,
			clipped = move.clipped,
		})
		local humanoid = if fromPet then nil else root.Parent:FindFirstChildOfClass("Humanoid")
		cast.moveRecord = Movement.Begin({
			key = moveKey(player, casterKey),
			actor = if fromPet then "pet" else "avatar",
			kind = move.kind,
			from = move.from,
			to = move.to,
			start = moveStart,
			finish = moveFinish,
			height = move.height,
			direction = direction,
			-- The avatar root rides at its own height over the floor; the pet record at the pivot height.
			lift = if fromPet then Tuning.PivotHeight else math.max(0.5, position.Y - casterFloor.Y),
			root = if fromPet then nil else root,
			humanoid = humanoid,
			pet = if fromPet then root else nil,
			player = player,
			species = bodySpecies,
			castId = castId,
			immuneUntil = immuneUntil,
			immuneKey = if fromPet then "PetImmuneUntil" .. root.id else "AbilityImmuneUntil",
			requested = move.requested,
			legal = move.legal,
		})
		cast.move = move
	end

	if mirrorExit then
		cast.mirrorExit = mirrorExit
	end
	cast.params = params
	Ops.mirror.run(cast, spec.hookOps, now) -- L13 mirror: abilityKit.hook.mirror; nothing for kits without the op
	cast.params = nil

	local partsInfo = {}
	for _, part in parts do
		table.insert(partsInfo, {
			index = part.index,
			at = part.at,
			endsAt = part.endsAt,
			token = part.footprint.token,
			share = part.share,
			sweep = part.sweep, -- { duration, passes }: the front reaches each point on the same clock as the server
			chain = part.chain and { jumps = part.chain.jumps or 3, range = part.chain.range or Verbs.CHAIN_RANGE, radius = part.chain.radius or Verbs.CHAIN_RADIUS, delay = part.chain.delay or Verbs.CHAIN_DELAY },
			echo = part.echo,
			jinx = part.jinx,
			bank = part.bank,
			catch = part.catch,
			airtime = part.airtime, -- S26 airtime: the in-air shock ring part
			rivets = part.rivets, -- S08 absorb: the rivet-burst part
			source = part.source,
			fromAbove = part.fromAbove, -- S30 crit: this part lands from above (nil for every other kit)
		})
	end
	Ops.fold.run(cast, spec.hookOps, fold, now) -- S42 fold: meridians and abilityKit.hook.fold; nothing for kits without the op
	local kitInfo = Events.Kit({
		speciesId = speciesId,
		kitId = kit.id,
		slot = row.slot,
		beat = beatIndex,
		beats = spec.beats,
		finisher = spec.finisher,
		name = row.name,
		tier = spec.tier,
		residue = spec.residue or kit.residue or Kits.DEFAULT_RESIDUE,
		archetype = spec.archetype,
		token = spec.footprint.token,
		footprint = Tokens.Describe(footprint),
		tempo = timing.tempo,
		windupAt = windupAt,
		releaseAt = releaseAt,
		contactAt = contactAt,
		tailUntil = tailUntil,
		parts = partsInfo,
		palette = kit.palette,
		movement = moveInfo,
		caster = Events.Caster(if fromPet then "pet" else "avatar", player.UserId, teamSlot, bodySpecies),
	})
	if next(cast.hook) ~= nil then
		kitInfo.hook = cast.hook -- generic per-cast hook state (batch 1, G5); nil for a cast whose ops record none
	end
	cast.kitInfo = kitInfo
	casts[castId] = cast
	if fromPet and target then
		CastAdvisor.TrackCast(castId, target, cast.fullDamage, tailUntil)
	end

	-- `kit` stays the species string on every cast (BatCombatController compares it to BatKit); the
	-- migrated cast's data rides in Events.KIT_FIELD ("abilityKit"), per the 29 Nov interfaces page.
	local payload = table.clone(info)
	payload[Events.KIT_FIELD] = kitInfo
	local ownerPayload = table.clone(payload)
	ownerPayload.sequence = ctx.request and ctx.request.sequence
	ownerPayload.token = state.token
	ownerPayload.expiresAt = expiry
	ownerPayload.lockExpiresAt = state.lockUntil
	local spectator = if #audience > 1 then Enemies.ObserverPayload(payload, player.UserId) else nil
	for _, observer in audience do
		host.fxRemote:FireClient(observer, "CastAccepted", if observer == player then ownerPayload else spectator)
	end
	logEvent("CastAccepted", ownerPayload)
	if host.record then
		host.record("CastAccepted", now, ownerPayload)
	end
	if moveInfo then
		send(cast, "CasterMove", moveInfo)
	end
	return { kind = "CastAccepted", payload = ownerPayload, cast = cast }
end

-- Manual cast from PetCombatManager.onRequest after its validate() passed. `move` is ManualMove()'s adapter.
function Mechanics.Accept(player, state, request, move, root, now)
	local verdict = accept({ player = player, state = state, request = request, row = move.mechanics, kit = move.kit, root = root, now = now })
	verdict.cast = nil
	return verdict
end

-- Autonomous cast for one team pet. Returns true when this pet is migrated (handled here, whether or
-- not it cast); false sends it down the legacy path.
function Mechanics.TryPet(player, state, pet, now)
	local kit = Mechanics.PetKit(player, pet.id)
	if not kit then
		return false
	end
	if isStudio and player:GetAttribute("AbilityFixtureHold") then
		return true -- Studio fixtures hold the migrated pet's own clock; Test("cast", { pet }) still drives it
	end
	local target = pet.target
	if not target or target.hp <= 0 or now < (pet.readyAt or 0) or player:GetAttribute("PetDown" .. pet.id) then
		return true
	end
	if Movement.Get(moveKey(player, pet.id)) then
		return true
	end
	local distance = Targeting.Distance(pet.Position, target.hull.CFrame, target.hull.Size)
	local level = player:GetAttribute("PetLevel" .. pet.id) or 1
	local cdMod = math.max(0.35, player:GetAttribute("BatCooldownMultiplier") or 1)
	local candidates = {}
	for index = 1, 5 do
		local row = kit.bySlot[index]
		if row and level >= row.level then
			local baseSpec = if row.beats then row.beats[1] else row
			local resolved = Tempo.Resolve(baseSpec, row.slot, row.tempo)
			local modifier = if row.slot == "M1" then 1 else cdMod
			table.insert(candidates, {
				item = row,
				slot = index,
				damage = CastAdvisor.MigratedRowDamage(player, pet.id, row, nil),
				cooldown = resolved.cooldown * modifier,
				ready = now >= (state.petDeadlines[row.id] or 0),
				inRange = distance <= row.reach + (pet.reachBonus or 0),
			})
		end
	end
	local ownM1 = CastAdvisor.PetM1Damage(player, pet.id, kit)
	local teamM1 = CastAdvisor.TeamM1Damage(player, state, target, Mechanics.PetKit)
	while #candidates > 0 do
		local row = CastAdvisor.Select({
			petId = pet.id,
			target = target,
			now = now,
			ownM1Damage = ownM1,
			teamM1Damage = teamM1,
			moves = candidates,
		})
		if not row then
			return true
		end
		-- Team cast lane: a special starts only when the owner's lane is free (TeamCastLane). A held row is
		-- dropped from this tick's candidates like a movement-blocked one, so the pet keeps its basics going.
		local laneSlot = 1
		for _, candidate in candidates do
			if candidate.item == row then
				laneSlot = candidate.slot
				break
			end
		end
		if Lane.Allow(player, state, pet.id, laneSlot, now) then
			local verdict = accept({ player = player, state = state, row = row, kit = kit, root = pet, now = now, fromPet = true, petTarget = target })
			if verdict.kind == "CastAccepted" then
				local waited = Lane.Commit(player, state, pet.id, laneSlot, now, verdict.cast and verdict.cast.contactAt)
				if waited > 0 and state.petDeadlines[row.id] then
					-- The wait is credited back, so the lane changes when a move fires and not how often.
					state.petDeadlines[row.id] -= waited
					host.roles.SetCooldown(player, "pet:" .. row.id, state.petDeadlines[row.id])
				end
				return true
			end
		end
		-- Movement-blocked row: drop it from this tick's candidates and pick the next justified move.
		for i = #candidates, 1, -1 do
			if candidates[i].item == row then
				table.remove(candidates, i)
				break
			end
		end
	end
	return true
end

-- Team tick: an ability move owns the pet's position while it runs. Returns the pet record or nil.
function Mechanics.StepPetMotion(player, pet, species, now)
	if not pet then
		return nil
	end
	return Movement.StepPet(moveKey(player, species), pet, now)
end

-- ── Resolution ───────────────────────────────────────────────────────────────────────────────────

local function logCast(cast, kind, now, extra)
	if not isStudio then
		return
	end
	local entry = {
		kind = kind,
		castId = cast.info.castId,
		row = cast.row.id,
		variant = cast.row.variant,
		slot = cast.row.slot,
		beat = cast.beat,
		comboGap = cast.comboGap,
		actor = if cast.fromPet then cast.casterKey else "avatar",
		tempo = cast.timing.tempo,
		windup = cast.timing.windup,
		cooldown = cast.timing.cooldown,
		baseCooldown = cast.timing.baseCooldown,
		damageMultiplier = cast.timing.damage,
		unit = cast.unit,
		acceptedAt = cast.info.acceptedAt,
		releaseAt = cast.releaseAt,
		contactAt = cast.contactAt,
		tailUntil = cast.tailUntil,
		resolvedAt = now,
		token = cast.spec.footprint.token,
		footprint = Tokens.Describe(cast.footprint),
		hits = summarizeHits(cast.results),
		verbs = cast.verbLog,
		hook = cast.hookLog,
		weakPointHits = cast.weakPointHits, -- S06 markBonus (nil for every kit without the op)
		parts = cast.partLog,
		move = cast.move and {
			kind = cast.move.kind,
			from = cast.move.from,
			to = cast.move.to,
			requested = cast.move.requested,
			legal = cast.move.legal,
			clipped = cast.move.clipped,
			wall = cast.move.wall,
			samples = cast.moveRecord and cast.moveRecord.samples,
		},
	}
	for key, value in extra or {} do
		entry[key] = value
	end
	record(studioLog, entry, 400)
end

-- Ops/ tail seam (README at the loader): every op entry of the cast's row whose module has `tail`, in hookOps order.
local function opsTail(cast, now)
	for _, op in cast.spec.hookOps or {} do
		local m = Ops[op.op]
		if m and m.tail then
			m.tail(opCtx, cast, op, now)
		end
	end
end

local function hasTail(cast)
	for _, op in cast.spec.hookOps or {} do
		local m = Ops[op.op]
		if m and m.tail then
			return true
		end
	end
	return false
end

local function cancel(cast, now, reason)
	casts[cast.info.castId] = nil
	CastAdvisor.ClearCast(cast.info.castId)
	if cast.moveRecord and not cast.moveRecord.done then
		Movement.Finish(cast.moveRecord, true)
	end
	local info = cast.info
	send(cast, "CastResolved", {
		castId = info.castId,
		ownerId = info.ownerId,
		kit = info.kit,
		slot = info.slot,
		action = info.action,
		solo = info.solo,
		actor = info.actor,
		resolvedAt = now,
		outcome = "canceled",
		point = cast.origin,
		normal = Vector3.zero,
		blastCenter = cast.origin,
		origin = cast.origin,
		direction = cast.direction,
		targets = {},
		hits = {},
		migrated = true,
		reason = reason,
	})
	logCast(cast, "Canceled", now, { reason = reason })
	for _, moon in cast.orbitMoons or {} do -- S52 orbit: nil for every kit without the op
		if now < moon.plantedAt then
			Hooks.Remove(cast.hooks, moon) -- a moon of a cast canceled before its first damaging frame never rises
		end
	end
	if hasTail(cast) then
		cast.canceled = reason
		opsTail(cast, now) -- Ops/ tail seam: a canceled cast's tail ends now
	end
end

local function resolveCast(cast, now)
	casts[cast.info.castId] = nil
	CastAdvisor.ClearCast(cast.info.castId)
	local info = cast.info
	local last = cast.parts[#cast.parts].footprint
	send(cast, "CastResolved", {
		castId = info.castId,
		ownerId = info.ownerId,
		kit = info.kit,
		slot = info.slot,
		action = info.action,
		solo = info.solo,
		actor = info.actor,
		resolvedAt = now,
		outcome = if #cast.results > 0 then "enemy" else "air",
		point = last.origin,
		normal = UP,
		blastCenter = last.origin,
		origin = cast.origin,
		direction = cast.direction,
		targets = cast.results,
		beat = cast.beat,
		hitsAlreadyShown = #cast.parts > 1 or cast.pulsed == true,
		hits = cast.hits,
		migrated = true,
	})
	logCast(cast, "Resolved", now)
	if hasTail(cast) then
		table.insert(tailCasts, cast) -- Ops/ tail seam: fired by Step at cast.tailUntil
	end
end

local function emitVerb(cast, verb, targets, origin, now, part, extra)
	local payload = Events.Verb(cast.info.castId, cast.info.ownerId, verb, now, origin, targets, part)
	for key, value in extra or {} do
		payload[key] = value
	end
	table.insert(cast.verbLog, { verb = verb, part = part, at = now, count = #targets, targets = (function()
		local list = {}
		for _, t in targets do
			table.insert(list, {
				id = t.enemyId or t.ally,
				boss = t.boss,
				from = t.from,
				to = t.to,
				height = t.height,
				duration = t.duration,
				phase = t.phase,
				delayed = t.delayed,
			})
		end
		return list
	end)() })
	send(cast, "CastVerb", payload)
end

-- CastPulse for one damaging moment of a multi-moment cast (sweep step, chain node, hazard planting).
local function pulse(cast, part, now, point, targets, extra)
	local info = cast.info
	local payload = {
		castId = info.castId,
		action = info.action,
		ownerId = info.ownerId,
		kit = info.kit,
		point = point,
		impactAt = now,
		targets = targets,
		beat = part.index,
		migrated = true,
	}
	for key, value in extra or {} do
		payload[key] = value
	end
	cast.pulsed = true
	send(cast, "CastPulse", payload)
end

local function applyDamage(cast, now, enemy, point, damage, tag)
	cast.applications[enemy.id] = nil
	local above = cast.critPart == true -- S30 crit: set only while a fromAbove part of a crit-op cast resolves
	local aboveCrit
	if above then
		aboveCrit = cast.criticals[enemy.id]
		cast.criticals[enemy.id] = true
	end
	local mark, markState, priorCrit
	if cast.markBonus then
		mark, markState = markBonusMark(cast, enemy, now)
		if mark then
			if cast.markBonus.crit then
				priorCrit = cast.criticals[enemy.id]
				cast.criticals[enemy.id] = true
			end
			damage *= cast.markBonus.factor or 1
		end
	end
	cast.damage = damage
	local result = host.apply(cast, now, enemy, point)
	if mark then
		if cast.markBonus.crit then
			cast.criticals[enemy.id] = priorCrit -- the guaranteed crit covers this hit only
		end
		if result then
			result.weakPoint = true
			cast.weakPointHits = (cast.weakPointHits or 0) + 1
			if cast.markBonus.consume and markState.marks[enemy.id] == mark then
				markState.marks[enemy.id] = nil
				if type(mark.data) == "table" and mark.data.charm then -- S51 charm broken by a hit (batch 3)
					cast.hookLog = cast.hookLog or {}
					table.insert(cast.hookLog, { op = "charm", broken = enemy.id, from = mark.data.castId, damage = result.damage })
				end
			end
			if cast.markBonus.verb then -- S37 markBonus `verb`: the bonus hit also takes this verb (flushed per part)
				cast.markBonusHits = cast.markBonusHits or {}
				table.insert(cast.markBonusHits, { enemy = enemy, point = point })
			end
		end
	end
	if above then
		cast.criticals[enemy.id] = aboveCrit -- the guaranteed crit covers this part's hits only
		if result then
			result.fromAbove = true
			cast.aboveHits = (cast.aboveHits or 0) + 1
		end
	end
	if result then
		if tag then
			result[tag] = true
		end
		table.insert(cast.results, result)
		table.insert(cast.hits, Events.Hit(enemy.id, point, result.damage, result.crit))
	end
	return result
end

-- S37 markBonus `verb`: give this part's bonus hits their verb, after the part's own verbs. Inert unless filled.
local function flushMarkBonusVerb(cast, part, now)
	local list = cast.markBonusHits
	if not list or #list == 0 then
		return
	end
	cast.markBonusHits = nil
	local spec = cast.markBonus and cast.markBonus.verb
	if type(spec) ~= "table" then
		return
	end
	for _, own in part.verbs or {} do
		if own.verb == spec.verb then
			return -- the part already gives every enemy it hit this verb
		end
	end
	local groups = Verbs.OnHits({
		generations = cast.generations,
		footprint = part.footprint,
		hooks = cast.hooks,
		castId = cast.info.castId,
		kitId = cast.kitId,
	}, { spec }, list, now)
	for _, group in groups do
		emitVerb(cast, group.verb, group.targets, part.footprint.origin, now, part.index, { markBonus = true })
	end
	if #groups > 0 then
		Hooks.Publish(cast.hooks, now)
	end
end

-- Planted floor echoes (S02 Echowing's hook, Phase 2 pilot; coordinator seam decisions 3 and 7, 29 Nov). Additive:
-- only a kit whose hookOps name `at = "hits"`, `at = "lane"` or `detonate` with `planted` reaches these.
--   { op = "plant", kind, at = "hits", lifetime?, radius? }  one object per hit point, on the floor under it
--   { op = "plant", kind, at = "lane", count = 3, lifetime?, radius? }  evenly along a lane footprint
--   { op = "detonate", planted = kind, radius = 10, damage? }  a D-S disc of `radius` at every live object of
--     that kind, then removes them. No hit cap (owner, 29 Nov): an enemy under several overlapping objects is hit
--     once per object.
-- Batch 1 additions (S10 Voltquill's "Lightning rods" hook; registry op, owner S10). Inert unless a kit names them:
--   { op = "detonate", planted = kind, keep = true, radius?, damage? }  the same strike at every live object of the
--     kind in the caster's current zone, WITHOUT removing it (a lightning rod or relay stays planted for its full
--     lifetime). Objects in another zone are left untouched (no damage, no event). No cap. Events: one Mark
--     CastVerb; per object a target { phase = "strike", rod = id, radius } (no `ground`, so no sigil is redrawn or
--     burst), per enemy hit { phase = "detonate", rod = id, damage } (no `ground`).
--   { op = "plant", kind, at = "ring", count, ringRadius?, phase?, lifetime?, radius? }  `count` objects evenly on
--     a circle round the footprint centre (disc/ring origin, fan origin + 0.55 radius along the aim, lane or path
--     midpoint), starting on the aim and turned by `phase` degrees. ringRadius defaults to half the shape's radius.
--   Any op may carry `part = n`: it then runs only on MULTI part n (ops otherwise run on every damaging part).
-- Area scope (owner, 29 Nov): an object remembers the zone its caster was in when it was planted. Detonation
-- queries only enemies of the caster's current zone, and an object planted in another zone is removed unexploded
-- (sent as a skipped detonation so clients clear it).
-- Every planting and detonation goes out as a ground Mark CastVerb (target enemyId nil, ground = true, radius,
-- echo = object id), so clients draw and burst each echo where it lies.
-- Hook op "ricochet" (S12 Shellsling, The shield; batch 1, approved by the batch lead 30 Nov, proposal numbers): the
-- shell always comes back. MULTI parts tagged `bank` are the fixed points it banks off; each bank part that strikes
-- at least one enemy adds one ricochet to the cast. The part tagged `catch` (the return, or the merged shell landing)
-- deals its share x (1 + `perBank` x ricochets). Per cast only; the part queries stay zone-scoped; no hit or target
-- cap. Inert for any kit without a ricochet op (untagged parts never read it).
local function ricochetOp(cast)
	for _, op in cast.spec.hookOps or {} do
		if op.op == "ricochet" then
			return op
		end
	end
	return nil
end

-- Hook op "jinx" (shared mark detonation): on a part tagged `jinx`, every enemy this cast marked turns its
-- (interrupted) attack on its neighbours: each other enemy within `radius` of it takes the part's share. An enemy
-- beside three marked enemies takes three hits (no cap). Marks on enemies outside the caster's zone are dropped.
local function jinxNeighbours(cast, part, op, partResults, now, params)
	local castId = cast.info.castId
	local taken = Hooks.TakeMarks(cast.hooks, function(mark)
		return type(mark.data) == "table" and mark.data.castId == castId
	end, now)
	if #taken == 0 then
		return false
	end
	local candidates = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
	local inZone = {}
	for _, enemy in candidates do
		inZone[enemy] = true
	end
	local damage = cast.fullDamage * part.share
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	for _, mark in taken do
		local source = mark.enemy
		local centre = source.root.Position
		table.insert(targets, Events.VerbTarget(source.id, source.guardian, centre, centre, 0, 0, { phase = "detonate", jinx = true }))
		if inZone[source] then
			local fp = Tokens.Place({ token = "D-S" }, { caster = Vector3.new(centre.X, part.footprint.origin.Y, centre.Z) }, cast.direction)
			fp.radius = op.radius or 10
			local hits = 0
			for _, hit in Footprints.Query(fp, candidates, params) do
				if hit.enemy ~= source then
					local result = applyDamage(cast, now, hit.enemy, hit.point, damage, "jinxed")
					if result then
						hits += 1
						table.insert(partResults, result)
						table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, centre, hit.point, 0, 0, {
							phase = "detonate",
							jinx = true,
							source = source.id,
							damage = result.damage,
						}))
					end
				end
			end
			table.insert(cast.hookLog, { op = "jinx", source = source.id, hits = hits })
		end
	end
	emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	return true
end

-- No live-object cap (owner, 29 Nov: no hit caps). Batch 1 removed the 12-echo cap: every hit plants its echo.

local function plantMany(cast, part, op, points, now, params)
	local hooks = cast.hooks
	local lifetime = op.lifetime or 4
	local radius = op.radius or 10
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	for _, point in points do
		local floor = Geometry.Floor(point + UP * 3, params) or Vector3.new(point.X, part.footprint.origin.Y, point.Z)
		local object = Hooks.Plant(hooks, { kind = op.kind, position = floor, radius = radius, lifetime = lifetime, castId = cast.info.castId, zone = cast.info.zone }, now)
		table.insert(cast.hookLog, { op = "plant", kind = op.kind, id = object.id, position = floor, zone = cast.info.zone, expiresAt = object.expiresAt })
		table.insert(targets, Events.VerbTarget(nil, false, floor, floor, 0, lifetime, {
			phase = "apply",
			ground = true,
			radius = radius,
			echo = object.id,
		}))
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

local function plantPoints(part, op, partResults)
	local points = {}
	if op.at == "ring" then
		local fp = part.footprint
		local dir = flat(fp.direction or -Vector3.zAxis)
		dir = if dir.Magnitude > 1e-4 then dir.Unit else -Vector3.zAxis
		local side = Vector3.new(-dir.Z, 0, dir.X)
		local centre, size = fp.origin, fp.radius or fp.outer or ((fp.width or 16) * 0.5)
		if fp.kind == "fan" then
			centre = fp.origin + dir * ((fp.radius or 24) * 0.55)
			size = (fp.radius or 24) * 0.4
		elseif fp.kind == "lane" or fp.kind == "path" then
			centre = fp.origin + dir * ((fp.length or 0) * 0.5)
		end
		local count = math.max(1, op.count or 5)
		local r = op.ringRadius or size * 0.5
		local start = math.rad(op.phase or 0)
		for i = 0, count - 1 do
			local a = start + i * 2 * math.pi / count
			table.insert(points, centre + (dir * math.cos(a) + side * math.sin(a)) * r)
		end
		return points
	end
	if op.at == "hits" then
		for _, result in partResults do
			if typeof(result.hitPoint) == "Vector3" and not result.detonated then
				table.insert(points, result.hitPoint)
			end
		end
	else -- "lane": evenly spaced along the lane (or path) spine
		local fp = part.footprint
		local count = math.max(1, op.count or 3)
		local length = fp.length or 0
		for i = 1, count do
			table.insert(points, fp.origin + fp.direction * (length * i / (count + 1)))
		end
	end
	return points
end

-- Batch 2 (registry op `plant at="path"`, owner S57 Sunwheel "Footfalls"; S48 may reuse). Additive: only a kit whose
-- hookOps name `at = "path"` reaches it. Objects go through plantMany (floor drop, zone recorded, ground Mark apply).
--   { op = "plant", kind, at = "path", count, lifetime?, radius?, zigzag?, spiral? }  `count` objects at fractions i/count
--     (i = 1..count) along a route: the caster's validated move (cast.move.from -> to) when the cast moved; otherwise
--     the part's spine (lane origin -> origin + length, path points, fan vertex -> vertex + radius, disc or ring the
--     diameter along the aim). `zigzag = w` alternates the points w/2 to the left and right of the route (left first).
--   `spiral = turns` on a disc or ring part: an inward spiral from 0.92 to 0.12 of the radius, starting on the caster
--     side (-aim): point i sits at s = (i - 1) / (count - 1), angle pi + s * turns * 2pi in the (aim, right) axes.
-- No cap on objects or hits; ignited by the existing `detonate planted` (with or without `keep`).
local function pathPoints(cast, part, op)
	local fp = part.footprint
	local count = math.max(1, math.floor(op.count or 3))
	local dir = flat(fp.direction or cast.direction or -Vector3.zAxis)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else -Vector3.zAxis
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local points = {}
	if op.spiral and (fp.kind == "disc" or fp.kind == "ring") then
		local r0 = fp.radius or fp.outer or 16
		for i = 1, count do
			local s = if count > 1 then (i - 1) / (count - 1) else 0
			local a = math.pi + s * op.spiral * 2 * math.pi
			table.insert(points, fp.origin + (dir * math.cos(a) + side * math.sin(a)) * (r0 * (0.92 - 0.8 * s)))
		end
		return points
	end
	local route
	if cast.move then
		route = { cast.move.from, cast.move.to }
	elseif fp.kind == "path" and fp.points and #fp.points >= 2 then
		route = fp.points
	elseif fp.kind == "lane" then
		route = { fp.origin, fp.origin + dir * (fp.length or 0) }
	elseif fp.kind == "fan" then
		route = { fp.origin, fp.origin + dir * (fp.radius or 24) }
	else
		local r = fp.radius or fp.outer or 16
		route = { fp.origin - dir * r, fp.origin + dir * r }
	end
	local total = 0
	for i = 1, #route - 1 do
		total += flat(route[i + 1] - route[i]).Magnitude
	end
	for i = 1, count do
		local want = total * i / count
		local p = route[#route]
		local walked = 0
		for j = 1, #route - 1 do
			local seg = flat(route[j + 1] - route[j]).Magnitude
			if walked + seg >= want - 1e-6 then
				p = route[j]:Lerp(route[j + 1], if seg > 1e-6 then (want - walked) / seg else 1)
				break
			end
			walked += seg
		end
		if op.zigzag then
			p += side * (op.zigzag * 0.5) * (if i % 2 == 1 then -1 else 1)
		end
		table.insert(points, p)
	end
	return points
end

local function detonatePlanted(cast, part, op, partResults, now, params)
	local hooks = cast.hooks
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	local keep = op.keep == true
	for _, object in Hooks.Planted(hooks, op.planted, now) do
		local radius = op.radius or object.radius or 10
		if keep then
			-- Lightning rods (S10): strike without removing; an object in another zone is left untouched.
			if object.zone == cast.info.zone then
				local strikeFp = Tokens.Place({ token = "D-S" }, { caster = object.position }, cast.direction)
				strikeFp.radius = radius
				table.insert(targets, Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
					phase = "strike",
					rod = object.id,
					radius = radius,
				}))
				local hits = 0
				for _, hit in Footprints.Query(strikeFp, Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), params) do
					local result = applyDamage(cast, now, hit.enemy, hit.point, cast.unit * (op.damage or 1), "struck")
					if result then
						hits += 1
						table.insert(partResults, result)
						table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, object.position, hit.point, 0, 0, {
							phase = "detonate",
							rod = object.id,
							damage = result.damage,
						}))
					end
				end
				table.insert(cast.hookLog, { op = "detonate", keep = true, planted = op.planted, id = object.id, position = object.position, hits = hits })
			end
			continue
		end
		Hooks.Remove(hooks, object)
		if object.zone ~= cast.info.zone then
			-- Planted in an area the caster has left: removed without damage.
			table.insert(targets, Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
				phase = "detonate",
				ground = true,
				radius = radius,
				echo = object.id,
				skipped = true,
			}))
			table.insert(cast.hookLog, { op = "detonate", planted = op.planted, id = object.id, position = object.position, skipped = true })
			continue
		end
		local groundFp = Tokens.Place({ token = "D-S" }, { caster = object.position }, cast.direction)
		groundFp.radius = radius
		table.insert(targets, Events.VerbTarget(nil, false, object.position, object.position, 0, 0, {
			phase = "detonate",
			ground = true,
			radius = radius,
			echo = object.id,
		}))
		local hits = 0
		for _, hit in Footprints.Query(groundFp, Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), params) do
			local result = applyDamage(cast, now, hit.enemy, hit.point, cast.unit * (op.damage or 1), "detonated")
			if result then
				hits += 1
				table.insert(partResults, result)
				table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, object.position, object.position, 0, 0, {
					phase = "detonate",
					ground = true,
					damage = result.damage,
				}))
			end
		end
		table.insert(cast.hookLog, { op = "detonate", planted = op.planted, id = object.id, position = object.position, hits = hits })
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

-- Hook op "cover" (S03 Prismhorn "Constructs", batch 1 registry, lead approved 30 Nov). Additive: only a kit whose
-- hookOps name `cover` reaches it. It plants hard-light panes that stay as real cover:
--   { op = "cover", kind, at = "front", offset = 4, width, height, depth?, lifetime = 3, radius? }  one pane
--     `offset` studs ahead of the caster, facing the cast aim
--   { op = "cover", kind, at = "ring", count = 6, ringRadius = 6, width, height, ... }  `count` panes on a circle
--     round the footprint centre, each facing outward
-- Each pane is a Hooks planted object (so `detonate planted = kind` shatters and removes it, no cap), announced as a
-- ground Mark apply like `plant at = "hits"` (echo = id, pane = { normal, width, height }). Every `tick` (0.25 s) the
-- owner's avatar and team pets standing behind a pane, relative to the nearest enemy of the pane's zone within 60
-- studs (on the far side of the pane plane, within `depth` of it and within half the width + 1.5 to the side), hold
-- the encounter's Guard (PrismGuardUntil / PetGuardUntil<species>, Verbs' 30%) for `guardFor` (0.4 s) more. With no
-- enemy near, the pane's own facing decides. A pane grants nothing to anyone outside its zone's fight.
local COVER_TICK, COVER_GUARD, COVER_THREAT = 0.25, 0.4, 60

local function plantCover(cast, part, op, now, params)
	local hooks = cast.hooks
	local fp = part.footprint
	local aim = flat(cast.direction)
	aim = if aim.Magnitude > 1e-4 then aim.Unit else -Vector3.zAxis
	local spots = {}
	if op.at == "ring" then
		local count = math.max(1, op.count or 6)
		local ringRadius = op.ringRadius or 6
		local centre = fp.origin
		for i = 1, count do
			local a = (i - 0.5) / count * math.pi * 2
			local outward = (aim * math.cos(a) + Vector3.new(-aim.Z, 0, aim.X) * math.sin(a)).Unit
			table.insert(spots, { position = centre + outward * ringRadius, normal = outward })
		end
	else -- "front": one pane ahead of the caster
		local base = if cast.fromPet and cast.pet then cast.pet.Position else cast.origin
		table.insert(spots, { position = base + aim * (op.offset or 4), normal = aim })
	end
	local lifetime = op.lifetime or 3
	local radius = op.radius or 9
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	for _, spot in spots do
		local floor = Geometry.Floor(spot.position + UP * 3, params) or Vector3.new(spot.position.X, fp.origin.Y, spot.position.Z)
		local object = Hooks.Plant(hooks, {
			kind = op.kind or "Pane",
			position = floor,
			radius = radius,
			lifetime = lifetime,
			castId = cast.info.castId,
			zone = cast.info.zone,
			tick = op.tick or COVER_TICK,
			cover = {
				owner = cast.owner,
				normal = spot.normal,
				width = op.width or 8,
				depth = op.depth or 8,
				guardFor = op.guardFor or COVER_GUARD,
				covered = {},
			},
		}, now)
		table.insert(cast.hookLog, { op = "cover", kind = object.kind, id = object.id, position = floor, zone = cast.info.zone, expiresAt = object.expiresAt })
		table.insert(targets, Events.VerbTarget(nil, false, floor, floor, 0, lifetime, {
			phase = "apply",
			ground = true,
			radius = radius,
			echo = object.id,
			pane = { normal = spot.normal, width = op.width or 8, height = op.height or 20 },
		}))
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, fp.origin, now, part.index)
	end
	return #targets > 0
end

-- Paired doors (batch 1, registry ops `plant at="pairs"` and `relay`, owner S07 Switchstep; lead approved 30 Nov).
-- Additive and inert unless a kit names them. No hit or target cap; the caster's current zone only.
--   { op = "plant", kind, at = "pairs", pairs = { { doorA, doorB }, ... }, lifetime?, radius? }  plants every pair once
--     per cast (on the first damaging part to finish). A door is { anchor = "caster" | "target" | "moveEnd" |
--     "footprint", forward?, side?, lift?, stand? } in the cast's aim frame (side toward the caster's right); its floor
--     point is the floor under that spot. The two doors of a pair are linked (hue 1 teal, hue 2 orange). Each goes
--     out as a ground Mark apply target { ground, radius, echo = id, door = id, pair = id, hue, stand, lift }.
--   { op = "relay", kind, share = 0.5, radius?, own?, carry?, part? }  after each damaging part (a sweep at its end),
--     every live door of `kind` of this caster in its current zone whose floor point lies inside the part's footprint
--     (doors this same cast planted are skipped unless `own`) relays the part out of its paired door: a D-S disc of
--     `radius` (default the door's radius) at the pair, part damage x `share`, every enemy in it. One hop: a relayed
--     strike never relays again. `carry = true` first moves the enemies inside the entry door's disc to the same offset
--     round its pair (EnemyService.Displace, 0.12 s; bosses and guardians refuse it, as for every displacement).
--     `part = n` limits the op to MULTI part n. Events: one Mark CastVerb per part, a ground-less target per relay
--     { phase = "detonate", relay = true, door, exit, radius, carried = { ids } } (no `ground`, so the door sigils stay,
--     S10's keep convention) and per enemy hit { phase = "detonate", relay = exit id, damage } (no `ground`).
local DOOR_CARRY_TIME = 0.12 -- proposal: a carried enemy crosses between doors in 0.12 s

local function doorPoint(cast, part, door, params)
	local base = if door.anchor == "target" then cast.info.aim
		elseif door.anchor == "moveEnd" then (cast.move and cast.move.to or cast.casterFloor)
		elseif door.anchor == "footprint" then part.footprint.origin
		else cast.casterFloor
	local dir = flat(cast.direction)
	dir = if dir.Magnitude > 1e-4 then dir.Unit else -Vector3.zAxis
	local p = base + dir * (door.forward or 0) + Tokens.Right(dir) * (door.side or 0)
	return Geometry.Floor(p + UP * 3, params) or Vector3.new(p.X, base.Y, p.Z)
end

local function plantPairs(cast, part, op, now, params)
	cast.pairsPlanted = cast.pairsPlanted or {}
	if cast.pairsPlanted[op] then
		return false
	end
	cast.pairsPlanted[op] = true
	local hooks = cast.hooks
	local lifetime = op.lifetime or 5
	local radius = op.radius or 7
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	for _, pair in op.pairs or {} do
		local placed = {}
		for hue = 1, 2 do
			local door = pair[hue]
			local floor = doorPoint(cast, part, door, params)
			placed[hue] = Hooks.Plant(hooks, {
				kind = op.kind,
				position = floor,
				radius = radius,
				lifetime = lifetime,
				castId = cast.info.castId,
				zone = cast.info.zone,
				hue = hue,
				stand = door.stand or "up",
				lift = door.lift or 0,
			}, now)
		end
		placed[1].partner, placed[2].partner = placed[2], placed[1]
		for hue = 1, 2 do
			local object = placed[hue]
			table.insert(cast.hookLog, { op = "plant", kind = op.kind, id = object.id, pair = object.partner.id, hue = hue, position = object.position, zone = object.zone, expiresAt = object.expiresAt })
			table.insert(targets, Events.VerbTarget(nil, false, object.position, object.position, 0, lifetime, {
				phase = "apply",
				ground = true,
				radius = radius,
				echo = object.id,
				door = object.id,
				pair = object.partner.id,
				hue = hue,
				stand = object.stand,
				lift = object.lift,
			}))
		end
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

local function relayDoors(cast, part, op, partResults, now, params)
	if op.part ~= nil and op.part ~= part.index then
		return false
	end
	local hooks = cast.hooks
	local castId = cast.info.castId
	local live = Hooks.Planted(hooks, op.kind, now)
	local alive = {}
	for _, object in live do
		alive[object] = true
	end
	local candidates
	local targets = {}
	local share = op.share or 0.5
	cast.hookLog = cast.hookLog or {}
	for _, door in live do
		local exit = door.partner
		if door.zone ~= cast.info.zone or not exit or not alive[exit] then
			continue
		end
		if not op.own and door.castId == castId then
			continue
		end
		if not Tokens.Contains(part.footprint, door.position, 0) then
			continue
		end
		candidates = candidates or Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
		local radius = op.radius or door.radius or 7
		local carried = {}
		if op.carry then
			local entryFp = Tokens.Place({ token = "D-S" }, { caster = door.position }, cast.direction)
			entryFp.radius = radius
			for _, hit in Footprints.Query(entryFp, candidates, params) do
				local enemy = hit.enemy
				local offset = flat(enemy.root.Position - door.position)
				local r = Enemies.Displace(enemy, cast.generations[enemy.id] or enemy.generation, {
					kind = "Push",
					to = exit.position + offset,
					duration = DOOR_CARRY_TIME,
				}, now)
				if r then
					table.insert(carried, enemy.id)
				end
			end
		end
		table.insert(targets, Events.VerbTarget(nil, false, door.position, exit.position, 0, DOOR_CARRY_TIME, {
			phase = "detonate",
			relay = true,
			door = door.id,
			exit = exit.id,
			radius = radius,
			carried = carried,
		}))
		local hits = 0
		if share > 0 then
			local exitFp = Tokens.Place({ token = "D-S" }, { caster = exit.position }, cast.direction)
			exitFp.radius = radius
			local damage = cast.fullDamage * part.share * share
			for _, hit in Footprints.Query(exitFp, candidates, params) do
				local result = applyDamage(cast, now, hit.enemy, hit.point, damage, "relayed")
				if result then
					hits += 1
					table.insert(partResults, result)
					table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, exit.position, hit.point, 0, 0, {
						phase = "detonate",
						relay = exit.id,
						damage = result.damage,
					}))
				end
			end
		end
		table.insert(cast.hookLog, { op = "relay", door = door.id, exit = exit.id, part = part.index, hits = hits, carried = #carried })
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

-- Hook op "lens" (S19): the strike and the plant after a damaging part (comment block at runLensAccept).
local function runLens(cast, part, op, partResults, now, params)
	local hooks = cast.hooks
	local kind = op.kind or "Lens"
	local radius = op.radius or 10
	local targets = {}
	cast.hookLog = cast.hookLog or {}
	local live = Hooks.Planted(hooks, kind, now)
	if op.strike ~= false then
		local share = op.share or 0.35
		local candidates
		for _, lens in live do
			if lens.zone ~= cast.info.zone or lens.castId == cast.info.castId then
				continue
			end
			if not Tokens.Contains(part.footprint, lens.position, 0) then
				continue
			end
			table.insert(targets, Events.VerbTarget(nil, false, lens.position, lens.position, 0, 0, {
				phase = "strike",
				lens = lens.id,
				radius = radius,
			}))
			candidates = candidates or Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
			local strikeFp = Tokens.Place({ token = "D-S" }, { caster = lens.position }, cast.direction)
			strikeFp.radius = radius
			local damage = cast.fullDamage * part.share * share
			local hits = 0
			for _, hit in Footprints.Query(strikeFp, candidates, params) do
				local result = applyDamage(cast, now, hit.enemy, hit.point, damage, "focused")
				if result then
					hits += 1
					table.insert(partResults, result)
					table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, lens.position, hit.point, 0, 0, {
						phase = "detonate",
						lens = lens.id,
						damage = result.damage,
					}))
				end
			end
			table.insert(cast.hookLog, { op = "lens", strike = lens.id, part = part.index, position = lens.position, hits = hits })
		end
	end
	if op.plant ~= false and lensPlantPart(cast, op) == part then
		local lifetime = op.lifetime or 10
		for _, old in live do
			Hooks.Remove(hooks, old)
			table.insert(targets, Events.VerbTarget(nil, false, old.position, old.position, 0, 0, {
				phase = "detonate",
				ground = true,
				radius = old.radius,
				echo = old.id,
				lens = true,
				skipped = true,
			}))
		end
		local centre = lensCentre(part.footprint)
		local floor = Geometry.Floor(centre + UP * 3, params) or Vector3.new(centre.X, part.footprint.origin.Y, centre.Z)
		local object = Hooks.Plant(hooks, { kind = kind, position = floor, radius = radius, lifetime = lifetime, castId = cast.info.castId, zone = cast.info.zone }, now)
		table.insert(cast.hookLog, { op = "lens", plant = object.id, part = part.index, position = floor, zone = cast.info.zone, replaced = #live, expiresAt = object.expiresAt })
		table.insert(targets, Events.VerbTarget(nil, false, floor, floor, 0, lifetime, {
			phase = "apply",
			ground = true,
			radius = radius,
			echo = object.id,
			lens = true,
		}))
	end
	if #targets > 0 then
		emitVerb(cast, "Mark", targets, part.footprint.origin, now, part.index)
	end
	return #targets > 0
end

-- Hook op "field" (S48 Cometrail, "The tail"; batch 2 registry op, owner S48; numbers are proposals). Inert unless a
-- kit names it:
--   { op = "field", verb = "Slow", kind = "IceTail"?, lifetime = 4, every = 0.5, width?, duration?, share?, part = n? }
--   At this part's contact it plants a lingering field on the part's own placed footprint: a lane or PATH narrowed to
--   `width` studs when given (the tail is narrower than the damaging lane), any other shape as placed, its sweep
--   dropped. Every `every` s (clamped 0.25-1) for `lifetime` s (clamped 1-8), every enemy of the caster's zone inside
--   it (enemy generations taken at planting, as a Burn field does) is Slowed for the Slow verb's duration, re-applied
--   each tick, so an enemy that crosses or stands in the tail stays Slowed for 3 s after it leaves. `share` > 0 also
--   deals share x the cast unit per tick to each enemy inside (none by default: the tail is control, not damage).
--   No hit or target cap. Bosses take Slow as from any Slow verb. Only verb = "Slow" is defined; any other is ignored.
--   Events: at planting one CastVerb "Slow" with no targets and field = { id, footprint, duration, tick, expiresAt,
--   kind, slowField = true }, so clients draw the tail for exactly its lifetime; per tick, a CastVerb "Slow" naming
--   only the enemies that were not already Slowed (target phase = "field", field = id), so the residue lands on entry.
-- S29 extension (batch 3 registry, owner S29; numbers are proposals): verb = "Stun" stuns each enemy that enters
--   the field once per field object (an enemy already stunned is skipped; guardians ignore Stun), and
--   at = "ring" | "lane" | "hits" with radius (default 5) plants one disc field per plantPoints point instead of one
--   on the part's footprint (S29's snow copies, kind "SnowCopy"). Without `at`, and for Slow, nothing changes.
local FIELD_VERBS = { Slow = true, Stun = true }
local function plantField(cast, part, op, now, params, partResults)
	local verb = op.verb or "Slow"
	if not FIELD_VERBS[verb] then
		return false
	end
	if op.at and partResults then
		local planted = false
		for _, point in plantPoints(part, op, partResults) do
			local disc = Tokens.Place({ token = "D-S" }, { caster = point }, cast.direction)
			disc.radius = op.radius or 5
			local one = { verb = verb, kind = op.kind, lifetime = op.lifetime, every = op.every, duration = op.duration, share = op.share }
			planted = plantField(cast, { footprint = disc, index = part.index }, one, now, params) or planted
		end
		return planted
	end
	local fp = table.clone(part.footprint)
	fp.sweep = nil
	if op.width and (fp.kind == "lane" or fp.kind == "path") then
		fp.width = op.width
	end
	local lifetime = math.clamp(op.lifetime or 4, 1, 8)
	local every = math.clamp(op.every or 0.5, 0.25, 1)
	local generations = {}
	for _, enemy in Enemies.Candidates(cast.owner, cast.info.zone) do
		generations[enemy.id] = enemy.generation
	end
	local object = Hooks.Plant(cast.hooks, {
		kind = op.kind or "SlowField",
		position = fp.origin,
		footprint = fp,
		lifetime = lifetime,
		tick = every,
		slowField = { verb = verb, duration = Verbs.Clamp(verb, "duration", op.duration) },
		damage = if op.share and op.share > 0 then cast.unit * op.share else nil,
		cast = cast,
		generations = generations,
		zone = cast.info.zone,
		castId = cast.info.castId,
	}, now)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "field", verb = verb, kind = object.kind, id = object.id, zone = cast.info.zone, expiresAt = object.expiresAt })
	emitVerb(cast, verb, {}, fp.origin, now, part.index, { field = {
		id = object.id,
		kind = object.kind,
		slowField = true,
		footprint = Tokens.Describe(fp),
		duration = lifetime,
		tick = every,
		expiresAt = object.expiresAt,
		residue = cast.kitInfo and cast.kitInfo.residue,
	} })
	return true
end

-- Op "balance" (S33): the Guard a full stack grants, at most once per caster every `guard.every` s.
local function balanceGuard(cast, op, now, reason)
	local guard = op.guard or {}
	local hooks = cast.hooks
	if hooks.balanceGuardAt and now < hooks.balanceGuardAt + (guard.every or 4) then
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "balance", phase = "guardSkipped", reason = reason })
		return false
	end
	hooks.balanceGuardAt = now
	local player = cast.owner
	local position = if cast.fromPet and cast.pet then cast.pet.Position else cast.origin
	local character = if cast.fromPet then nil else player.Character
	local spec = { verb = "Guard", duration = guard.duration or 2, radius = guard.radius or 12 }
	local allies, untilAt = Verbs.Guard(spec, { player = player, character = character, species = if cast.fromPet then cast.casterKey else nil, position = position }, teamOf(player), now)
	emitVerb(cast, "Guard", allies, position, now, 0, { factor = Verbs.GUARD_FACTOR, balance = reason })
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "balance", phase = "guard", reason = reason, allies = #allies, untilAt = untilAt })
	return true
end

-- Op "balance" (S33): `catch` boulders come home at this part's contact; refilling the stack grants the Guard.
local function catchBalance(cast, op, now)
	if (op.catch or 0) <= 0 then
		return false
	end
	local rule = (cast.kit.hook and cast.kit.hook.counters and cast.kit.hook.counters[op.counter]) or { max = 5 }
	local max = rule.max or 5
	local before = max - Hooks.Value(cast.hooks, op.counter, now)
	local after = max - Hooks.Add(cast.hooks, op.counter, -op.catch, rule, now)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "balance", phase = "catch", before = before, after = after })
	if before < max and after >= max then
		balanceGuard(cast, op, now, "catch")
	end
	return true
end

local function runHookOps(cast, part, partResults, now, params)
	local spec = cast.spec
	local hooks = cast.hooks
	local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
	local changed = false
	for _, op in spec.hookOps or {} do
		if op.part ~= nil and op.part ~= part.index then
			continue -- batch 1: an op with `part = n` runs only on MULTI part n
		end
		if op.op == "gain" and op.at ~= "accept" and op.at ~= "idle" then -- at = "accept" and "idle" gains run once in runWound
			if (not op.onHit or #partResults > 0) and not (op.notInWindow and showtimeWindow(hooks, op.counter, now)) then
				local value = Hooks.Add(hooks, op.counter, op.amount or 1, rules[op.counter], now)
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "gain", counter = op.counter, value = value })
				changed = true
			end
		elseif op.op == "plant" and op.at == "pairs" then
			changed = plantPairs(cast, part, op, now, params) or changed
		elseif op.op == "relay" then
			changed = relayDoors(cast, part, op, partResults, now, params) or changed
		elseif op.op == "plant" and (op.at == "hits" or op.at == "lane" or op.at == "ring") then
			changed = plantMany(cast, part, op, plantPoints(part, op, partResults), now, params) or changed
		elseif op.op == "plant" and op.at == "path" then
			changed = plantMany(cast, part, op, pathPoints(cast, part, op), now, params) or changed -- batch 2 (S57)
		elseif op.op == "jinx" then
			if part.jinx then
				changed = jinxNeighbours(cast, part, op, partResults, now, params) or changed
			end
		elseif op.op == "detonate" and op.planted then
			changed = detonatePlanted(cast, part, op, partResults, now, params) or changed
		elseif op.op == "cover" then
			changed = plantCover(cast, part, op, now, params) or changed
		elseif op.op == "lens" then
			changed = runLens(cast, part, op, partResults, now, params) or changed
		elseif op.op == "field" then
			changed = plantField(cast, part, op, now, params, partResults) or changed
		elseif op.op == "balance" then
			changed = catchBalance(cast, op, now) or changed
		elseif op.op == "plant" then
			local at = if op.at == "moveEnd" and cast.move then cast.move.to else part.footprint.origin
			-- Batch 1 (A2): record the caster's zone, so `detonate planted` does not treat it as planted in another zone.
			local object = Hooks.Plant(hooks, { kind = op.kind, position = at, lifetime = op.lifetime or 4, castId = cast.info.castId, zone = cast.info.zone }, now)
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "plant", kind = op.kind, id = object.id, position = at, expiresAt = object.expiresAt })
			changed = true
		elseif op.op == "near" then
			local count = 0
			for _, object in Hooks.Planted(hooks, op.kind, now) do
				if flat(object.position - part.footprint.origin).Magnitude <= (op.radius or 10) then
					count += 1
				end
			end
			if count > 0 and op.gain then
				local value = Hooks.Add(hooks, op.gain, count, rules[op.gain], now)
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "near", kind = op.kind, count = count, counter = op.gain, value = value })
				changed = true
			end
		elseif op.op == "detonate" then
			local fp = part.footprint
			local predicate = if op.scope == "all" then nil else function(mark)
				return Tokens.OverlapsBox(fp, mark.enemy.hull.CFrame, mark.enemy.hull.Size)
			end
			local taken = Hooks.TakeMarks(hooks, predicate, now)
			local targets = {}
			for _, mark in taken do
				local enemy = mark.enemy
				local point = Targeting.NearestPoint(enemy.hull.CFrame, enemy.hull.Size, fp.origin + UP * Tokens.SLAB_LIFT)
				local result = applyDamage(cast, now, enemy, point, cast.unit * (op.damage or 1), "detonated")
				if result then
					table.insert(partResults, result)
				end
				table.insert(targets, Events.VerbTarget(enemy.id, enemy.guardian, enemy.root.Position, enemy.root.Position, 0, 0, {
					phase = "detonate",
					damage = result and result.damage or 0,
				}))
			end
			local ground = Hooks.TakeGround(hooks, now)
			if ground and (op.scope == "all" or Tokens.Contains(fp, ground.position, ground.radius)) then
				local groundFp = Tokens.Place({ token = "D-S" }, { caster = ground.position }, cast.direction)
				groundFp.radius = ground.radius
				for _, hit in Footprints.Query(groundFp, Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), params) do
					local result = applyDamage(cast, now, hit.enemy, hit.point, cast.unit * (op.damage or 1), "detonated")
					if result then
						table.insert(partResults, result)
						table.insert(targets, Events.VerbTarget(hit.enemy.id, hit.enemy.guardian, ground.position, ground.position, 0, 0, {
							phase = "detonate",
							ground = true,
							damage = result.damage,
						}))
					end
				end
			elseif ground then
				hooks.ground = ground -- not reached by this footprint: keep it standing
			end
			if #targets > 0 then
				emitVerb(cast, "Mark", targets, fp.origin, now, part.index)
			end
			if op.gain and #taken > 0 then
				local value = Hooks.Add(hooks, op.gain, #taken, rules[op.gain], now)
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "detonate", taken = #taken, counter = op.gain, value = value })
			end
			changed = true
		elseif Ops[op.op] and Ops[op.op].part then -- Ops/ part seam (README): mirror, charm, sleep, stage, every batch 4 op
			changed = Ops[op.op].part(opCtx, cast, part, op, partResults, now, params) or changed
		end
	end
	if changed then
		Hooks.Publish(hooks, now)
	end
end

local function casterSide(cast, part, now, params)
	for _, spec in part.verbs do
		if spec.verb == "Burn" then
			local fpSpec = spec.footprint or { token = "D-S", scale = 0.85 }
			local field = Footprints.Place(fpSpec, { caster = part.footprint.origin }, cast.direction, nil, params)
			local duration = Verbs.Clamp("Burn", "duration", spec.duration)
			local generations = {}
			for _, enemy in Enemies.Candidates(cast.owner, cast.info.zone) do
				generations[enemy.id] = enemy.generation
			end
			-- ROAMER: `travel` studs moves the field along the cast aim over its lifetime (wall-clipped).
			local route
			if spec.travel and spec.travel > 0 then
				local to = Footprints.AimPoint(field.origin, cast.direction, nil, spec.travel, spec.travel, params)
				route = { from = field.origin, to = to }
			end
			local object = Hooks.Plant(cast.hooks, {
				kind = "Burn",
				position = field.origin,
				footprint = field,
				lifetime = duration,
				tick = Verbs.Clamp("Burn", "tick", spec.tick or 0.5),
				damage = cast.unit * (spec.damage or 0.15),
				cast = cast,
				generations = generations,
				route = route,
				hazard = spec.hazard == true,
			}, now)
			local description = {
				id = object.id,
				footprint = Tokens.Describe(field),
				duration = duration,
				tick = object.tick,
				expiresAt = object.expiresAt,
				route = route,
				residue = cast.kitInfo and cast.kitInfo.residue,
			}
			if spec.hazard then
				-- A roaming hazard that is not a burn residue: same ticking field, announced as a pulse.
				pulse(cast, part, now, field.origin, {}, { hazard = description })
			else
				emitVerb(cast, "Burn", {}, field.origin, now, part.index, { field = description })
			end
		elseif spec.verb == "Mark" and spec.ground then
			local lifetime = Verbs.Clamp("Mark", "lifetime", spec.lifetime)
			local radius = part.footprint.radius or 16
			local replaced = Hooks.MarkGround(cast.hooks, part.footprint.origin, radius, { castId = cast.info.castId }, lifetime, now)
			emitVerb(cast, "Mark", { Events.VerbTarget(nil, false, part.footprint.origin, part.footprint.origin, 0, lifetime, {
				phase = "apply",
				ground = true,
				radius = radius,
				replaced = replaced,
			}) }, part.footprint.origin, now, part.index)
			Hooks.Publish(cast.hooks, now)
		end
	end
end

local function release(cast, now)
	cast.released = true
	-- Today's CastReleased kind, so the Cast Director releases migrated casts on the same server beat.
	local info = cast.info
	send(cast, "CastReleased", {
		castId = info.castId,
		ownerId = info.ownerId,
		kit = info.kit,
		slot = info.slot,
		action = info.action,
		solo = info.solo,
		actor = info.actor,
		releaseAt = now,
		impactAt = cast.contactAt,
		origin = cast.origin,
		direction = cast.direction,
		endpoint = cast.parts[1].footprint.origin,
		migrated = true,
	})
	for _, spec in cast.spec.verbs or {} do
		if spec.verb == "Guard" then
			local player = cast.owner
			local position = if cast.fromPet then cast.pet.Position else cast.origin
			local character = if cast.fromPet then nil else player.Character
			local allies = Verbs.Guard(spec, { player = player, character = character, species = if cast.fromPet then cast.casterKey else nil, position = position }, teamOf(player), now)
			emitVerb(cast, "Guard", allies, position, now, 0, { factor = Verbs.GUARD_FACTOR })
		end
	end
	if cast.balance and cast.balance.full then
		balanceGuard(cast, cast.balance.op, now, "full") -- S33 balance: a cast from a full stack
	end
end

local function contact(cast, part, now, params)
	table.clear(cast.applications)
	local candidates = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
	local found = if part.jinx or part.held then {} else Footprints.Query(part.footprint, candidates, params)
	local partResults, hitEnemies = {}, {}
	local damage = cast.fullDamage * part.share
	local ricochet = if part.bank or part.catch then ricochetOp(cast) else nil
	if ricochet and part.catch then
		local factor = 1 + (ricochet.perBank or 0.2) * (cast.ricochets or 0)
		damage *= factor
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "ricochet", catch = part.index, ricochets = cast.ricochets or 0, factor = factor })
	end
	cast.critPart = cast.critAbove and part.fromAbove or nil -- S30 crit fromAbove (nil for every other kit)
	for _, hit in found do
		local result = applyDamage(cast, now, hit.enemy, hit.point, damage)
		if result then
			table.insert(partResults, result)
			table.insert(hitEnemies, hit)
		end
	end
	cast.critPart = nil
	local groups = Verbs.OnHits({
		generations = cast.generations,
		footprint = part.footprint,
		hooks = cast.hooks,
		castId = cast.info.castId,
		kitId = cast.kitId,
	}, part.verbs, hitEnemies, now)
	for _, group in groups do
		emitVerb(cast, group.verb, group.targets, part.footprint.origin, now, part.index)
	end
	if #groups > 0 then
		Hooks.Publish(cast.hooks, now)
	end
	flushMarkBonusVerb(cast, part, now) -- S37 markBonus `verb` (inert for every other kit)
	if ricochet and part.bank and #partResults > 0 then
		cast.ricochets = (cast.ricochets or 0) + 1
		cast.hookLog = cast.hookLog or {}
		table.insert(cast.hookLog, { op = "ricochet", bank = part.index, hits = #partResults, ricochets = cast.ricochets })
	end
	casterSide(cast, part, now, params)
	runHookOps(cast, part, partResults, now, params)
	if isStudio then
		cast.partLog = cast.partLog or {}
		table.insert(cast.partLog, { index = part.index, at = now, scheduled = part.at, hits = #partResults })
	end
	if part.chain and found[1] then
		-- CHAIN: the nearest enemy this part hit is the first node; the arc jumps on from there.
		local chained = {}
		for _, hit in found do
			chained[hit.enemy.id] = true
		end
		local chain = part.chain
		table.insert(cast.running, {
			kind = "chain",
			part = part,
			node = found[1].enemy,
			from = Geometry.Floor(found[1].enemy.root.Position, params),
			chained = chained,
			jumps = 0,
			maxJumps = chain.jumps or 3,
			range = chain.range or Verbs.CHAIN_RANGE,
			radius = chain.radius or Verbs.CHAIN_RADIUS,
			delay = chain.delay or Verbs.CHAIN_DELAY,
			damage = cast.fullDamage * part.share * (chain.damage or 1),
			nextAt = now + (chain.delay or Verbs.CHAIN_DELAY),
		})
	end
	if #cast.parts > 1 then
		local info = cast.info
		send(cast, "CastPulse", {
			castId = info.castId,
			action = info.action,
			ownerId = info.ownerId,
			kit = info.kit,
			point = part.footprint.origin,
			impactAt = now,
			targets = partResults,
			beat = part.index,
			phase = part.phase,
			migrated = true,
		})
	end
end

local function verbsOn(cast, part, hitEnemies, now)
	if #hitEnemies == 0 or #part.verbs == 0 then
		return
	end
	local groups = Verbs.OnHits({
		generations = cast.generations,
		footprint = part.footprint,
		hooks = cast.hooks,
		castId = cast.info.castId,
		kitId = cast.kitId,
	}, part.verbs, hitEnemies, now)
	for _, group in groups do
		emitVerb(cast, group.verb, group.targets, part.footprint.origin, now, part.index)
	end
	if #groups > 0 then
		Hooks.Publish(cast.hooks, now)
	end
end

-- A travelling front: every enemy inside the part's footprint is hit once per pass, on the frame the front
-- reaches it (Tokens.Arrival); each pass deals 1/passes of the part's damage. Returns true when done.
local function stepSweep(cast, running, now, params)
	local part = running.part
	local sweep = part.sweep
	local length = running.length
	local damage = cast.fullDamage * part.share / sweep.passes
	local fresh, freshHits = {}, {}
	local done = false
	cast.critPart = cast.critAbove and part.fromAbove or nil -- S30 crit fromAbove (nil for every other kit)
	while running.pass <= sweep.passes do
		local pass = running.pass
		local start = part.at + (pass - 1) * sweep.duration
		if now < start then
			break
		end
		local progress = math.clamp((now - start) / sweep.duration, 0, 1)
		local front = length * progress
		local reached = running.reached[pass]
		for _, hit in Footprints.Query(part.footprint, Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), params) do
			local enemy = hit.enemy
			if not reached[enemy.id] and Tokens.Arrival(part.footprint, enemy.hull.CFrame, enemy.hull.Size, pass) <= front + 1e-3 then
				reached[enemy.id] = true
				local result = applyDamage(cast, now, enemy, hit.point, damage)
				if result then
					result.pass = pass
					table.insert(fresh, result)
					table.insert(freshHits, hit)
					table.insert(running.results, result)
					if isStudio then
						table.insert(running.log, { id = enemy.id, pass = pass, at = now - part.at, front = front, damage = result.damage })
					end
				end
			end
		end
		running.front = front
		if progress < 1 then
			break
		end
		running.pass += 1
		done = running.pass > sweep.passes
	end
	cast.critPart = nil
	verbsOn(cast, part, freshHits, now)
	flushMarkBonusVerb(cast, part, now) -- S37 markBonus `verb` (inert for every other kit)
	if #fresh > 0 then
		pulse(cast, part, now, part.footprint.origin, fresh, { sweep = { pass = math.min(running.pass, sweep.passes), front = running.front, length = length } })
	end
	if done then
		casterSide(cast, part, now, params)
		runHookOps(cast, part, running.results, now, params)
		if isStudio then
			cast.partLog = cast.partLog or {}
			table.insert(cast.partLog, { index = part.index, at = now, scheduled = part.at, hits = #running.results, sweep = running.log })
		end
	end
	return done
end

-- One CHAIN jump per delay: from the last node to the nearest enemy within range that the chain has not
-- touched, where a disc of `radius` blasts (published with the pulse on its damaging frame).
local function stepChain(cast, running, now, params)
	if now < running.nextAt then
		return false
	end
	if running.jumps >= running.maxJumps then
		return true
	end
	local origin = running.node.root.Position
	local best, bestDistance
	for _, enemy in Enemies.Candidates(cast.owner, cast.info.zone, cast.generations) do
		if not running.chained[enemy.id] then
			local d = Targeting.Distance(origin, enemy.hull.CFrame, enemy.hull.Size)
			if d <= running.range and (not bestDistance or d < bestDistance) then
				best, bestDistance = enemy, d
			end
		end
	end
	if not best then
		return true
	end
	local at = Geometry.Floor(best.root.Position, params)
	local node = { token = "NODE", kind = "disc", scale = 1, origin = at, direction = cast.direction, radius = running.radius }
	local targets, hits = {}, {}
	for _, hit in Footprints.Query(node, Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), params) do
		if not running.chained[hit.enemy.id] then
			running.chained[hit.enemy.id] = true
			local result = applyDamage(cast, now, hit.enemy, hit.point, running.damage)
			if result then
				result.chain = running.jumps + 1
				table.insert(targets, result)
				table.insert(hits, hit)
			end
		end
	end
	running.jumps += 1
	verbsOn(cast, running.part, hits, now)
	pulse(cast, running.part, now, at, targets, {
		chain = { node = running.jumps, from = running.from, to = at, footprint = Tokens.Describe(node) },
	})
	if isStudio then
		cast.partLog = cast.partLog or {}
		table.insert(cast.partLog, { index = running.part.index, at = now, chain = running.jumps, node = best.id, hits = #targets })
	end
	running.node, running.from = best, at
	running.nextAt = now + running.delay
	return running.jumps >= running.maxJumps
end

-- A cover pane's tick (op "cover"): Guard for the owner's avatar and team pets standing behind it.
local function coverTick(_state, object, at)
	local cover = object.cover
	local player = cover.owner
	if typeof(player) ~= "Instance" or not player.Parent then
		return
	end
	local c = object.position
	local normal = cover.normal
	-- The threat side: the nearest live enemy of the pane's zone within 60 studs, else the pane's facing.
	local best, facing = COVER_THREAT, 1
	for _, enemy in Enemies.Candidates(player, object.zone) do
		local root = enemy.root
		if root then
			local d = flat(root.Position - c)
			if d.Magnitude < best then
				best = d.Magnitude
				facing = if d:Dot(normal) >= 0 then 1 else -1
			end
		end
	end
	local front = normal * facing
	local right = Vector3.new(-front.Z, 0, front.X)
	local function behind(position)
		local d = flat(position - c)
		local along = d:Dot(front)
		return along <= 0.5 and along >= -cover.depth and math.abs(d:Dot(right)) <= cover.width / 2 + 1.5
	end
	local untilAt = at + cover.guardFor
	local function extend(holder, key)
		holder:SetAttribute(key, math.max(holder:GetAttribute(key) or 0, untilAt))
	end
	local covered = 0
	local root = Enemies.Character(player)
	if root and root.Parent and behind(root.Position) then
		extend(root.Parent, "PrismGuardUntil")
		covered += 1
	end
	for _, species in teamOf(player) do
		local frame = player:GetAttribute("PetFrame" .. species)
		if typeof(frame) == "CFrame" and behind(frame.Position) then
			extend(player, "PetGuardUntil" .. species)
			covered += 1
		end
	end
	object.coverTicks = (object.coverTicks or 0) + 1
	object.coveredTicks = (object.coveredTicks or 0) + (if covered > 0 then 1 else 0)
	if isStudio and covered > 0 then
		record(studioLog, { kind = "CoverTick", castId = object.castId, pane = object.id, at = at, covered = covered }, 400)
	end
end

-- S48 "field" op: one tick of a lingering Slow field (see plantField).
local function fieldTick(_state, object, at)
	local cast = object.cast
	local now = Workspace:GetServerTimeNow()
	local params = Geometry.SolidParams()
	local entered, hits = {}, {}
	local tickCast
	for _, hit in Footprints.Query(object.footprint, Enemies.Candidates(cast.owner, object.zone, object.generations), params) do
		local enemy = hit.enemy
		local generation = object.generations[enemy.id]
		local was, r
		if object.slowField.verb == "Stun" then
			-- S29: one stun per enemy per field object.
			object.stunned = object.stunned or {}
			was = object.stunned[enemy.id] or (enemy.stunUntil ~= nil and now < enemy.stunUntil)
			if not was then
				r = Enemies.Stun(enemy, generation, object.slowField.duration, now, "Stun")
				object.stunned[enemy.id] = r ~= nil or nil
			end
		else
			was = enemy.slowUntil ~= nil and now < enemy.slowUntil
			r = Enemies.Slow(enemy, generation, object.slowField.duration, now)
		end
		if r and not was then
			local from = Geometry.Floor(enemy.root.Position, params) or enemy.root.Position
			table.insert(entered, Events.VerbTarget(enemy.id, enemy.guardian, from, from, 0, r.untilAt - now, {
				phase = "field",
				field = object.id,
				stretched = r.stretched,
			}))
		end
		if object.damage then
			tickCast = tickCast or {
				info = cast.info,
				owner = cast.owner,
				fromPet = cast.fromPet,
				target = nil,
				serial = cast.serial,
				origin = object.position,
				beat = "field",
				releaseAt = object.plantedAt,
				damage = object.damage,
				generations = object.generations,
				applications = {},
				criticals = NO_CRIT,
			}
			local result = host.apply(tickCast, now, enemy, hit.point)
			if result then
				table.insert(hits, result)
			end
		end
	end
	object.ticks = (object.ticks or 0) + 1
	if #entered > 0 then
		emitVerb(cast, object.slowField.verb, entered, object.position, now, nil, nil)
	end
	if #hits > 0 then
		send(cast, "CastPulse", {
			castId = cast.info.castId,
			action = cast.info.action,
			ownerId = cast.info.ownerId,
			kit = cast.info.kit,
			point = object.position,
			impactAt = now,
			targets = hits,
			beat = "field",
			fieldId = object.id,
			migrated = true,
		})
	end
	if isStudio then
		record(studioLog, { kind = "SlowFieldTick", castId = cast.info.castId, field = object.id, tick = object.ticks, at = at, entered = #entered, hits = summarizeHits(hits) }, 400)
	end
end

local function burnTick(_state, object, at)
	if object.slowField then
		return fieldTick(_state, object, at)
	end
	if object.orbit then
		return Ops.orbit.tickObject(_state, object, at)
	end
	if object.cover then
		return coverTick(_state, object, at)
	end
	if object.charm then
		return Ops.charm.tickObject(_state, object, at) -- S51 charm field (batch 3)
	end
	local opTick = opTicks[object.kind]
	if opTick then
		return opTick(opCtx, _state, object, at) -- Ops/ tick seam (README)
	end
	local cast = object.cast
	local now = Workspace:GetServerTimeNow()
	if object.route then
		-- A roaming field ticks where it is at this tick's time on its route.
		local k = math.clamp((at - object.plantedAt) / math.max(1e-3, object.lifetime), 0, 1)
		local position = object.route.from:Lerp(object.route.to, k)
		object.position = position
		object.footprint.origin = position
	end
	local tickCast = {
		info = cast.info,
		owner = cast.owner,
		fromPet = cast.fromPet,
		target = nil,
		serial = cast.serial,
		origin = object.position,
		beat = "burn",
		releaseAt = object.plantedAt,
		damage = object.damage,
		generations = object.generations,
		applications = {},
		criticals = NO_CRIT,
	}
	local params = Geometry.SolidParams()
	local targets = {}
	for _, hit in Footprints.Query(object.footprint, Enemies.Candidates(cast.owner, cast.info.zone, object.generations), params) do
		local result = host.apply(tickCast, now, hit.enemy, hit.point)
		if result then
			result.burn = true
			table.insert(targets, result)
		end
	end
	object.ticks = (object.ticks or 0) + 1
	object.tickLog = object.tickLog or {}
	table.insert(object.tickLog, { at = at, hits = #targets })
	if #targets > 0 then
		send(cast, "CastPulse", {
			castId = cast.info.castId,
			action = cast.info.action,
			ownerId = cast.info.ownerId,
			kit = cast.info.kit,
			point = object.position,
			impactAt = now,
			targets = targets,
			beat = "burn",
			burn = not object.hazard,
			hazard = object.hazard or nil,
			fieldId = object.id,
			migrated = true,
		})
	end
	if isStudio then
		record(studioLog, { kind = "BurnTick", castId = cast.info.castId, field = object.id, tick = object.ticks, at = at, position = object.position, hits = summarizeHits(targets) }, 400)
	end
end

local function invalid(cast, state, root)
	local info = cast.info
	if not state or state.token ~= cast.token or not root or not Enemies.Character(cast.owner)
		or state.lifeGeneration ~= info.lifeGeneration or state.zoneGeneration ~= info.zoneGeneration
	then
		return "caster"
	end
	if cast.fromPet and not cast.released then
		local species = cast.casterKey
		if state.pets[species] ~= cast.pet or cast.owner:GetAttribute("PetDown" .. species)
			or (cast.owner:GetAttribute("PetTeamSlot" .. species) or 0) == 0
		then
			return "pet"
		end
	end
	return nil
end

-- Heartbeat step, after the legacy cast loop. roots: [player] = avatar HRP or nil.
function Mechanics.Step(now, roots)
	if not host then
		return
	end
	Movement.Step(now)
	for key, recordValue in Movement.Active() do
		if recordValue.actor == "pet" then
			Movement.StepPet(key, recordValue.pet, now)
		end
	end
	local params
	for _, cast in casts do
		local state = host.sessions[cast.owner]
		local reason = invalid(cast, state, roots[cast.owner])
		if reason then
			cancel(cast, now, reason)
		else
			if not cast.released and now >= cast.releaseAt then
				release(cast, now)
			end
			while cast.nextPart <= #cast.parts and now >= cast.parts[cast.nextPart].at do
				params = params or Geometry.SolidParams()
				local part = cast.parts[cast.nextPart]
				if part.sweep then
					table.clear(cast.applications)
					table.insert(cast.running, {
						kind = "sweep",
						part = part,
						pass = 1,
						reached = { {}, {} },
						results = {},
						log = {},
						front = 0,
						length = Tokens.SweepLength(part.footprint),
					})
				else
					contact(cast, part, now, params)
				end
				cast.nextPart += 1
			end
			for index = #cast.running, 1, -1 do
				local running = cast.running[index]
				params = params or Geometry.SolidParams()
				local finished = if running.kind == "sweep" then stepSweep(cast, running, now, params) else stepChain(cast, running, now, params)
				if finished then
					table.remove(cast.running, index)
				end
			end
			if cast.nextPart > #cast.parts and #cast.running == 0 then
				resolveCast(cast, now)
			end
		end
	end
	Ops.sleep.step(now) -- S51 sleep (batch 3): returns at once while nobody sleeps
	for index = #tailCasts, 1, -1 do -- Ops/ tail seam (README): empty unless a resolved cast's row names a tail op
		local cast = tailCasts[index]
		if now >= cast.tailUntil then
			table.remove(tailCasts, index)
			opsTail(cast, now)
		end
	end
	Hooks.StepTicks(now, burnTick)
end

function Mechanics.PlayerRemoving(player)
	combos[player] = nil
	Hooks.Clear(player)
	for _, recordValue in Movement.Active() do
		if recordValue.player == player then
			Movement.Finish(recordValue, true)
		end
	end
end

-- ── Binding ──────────────────────────────────────────────────────────────────────────────────────

-- host = { sessions, roles, fxRemote, apply(cast, now, enemy, point), share(cast, kind, payload),
--          nextCastId() -> (castId, serial), record?(kind, at, payload) }
function Mechanics.Bind(bound)
	host = bound
	opCtx.host, opCtx.PetRoles = bound, bound.roles -- Ops/ ctx: PetRoles is the PetRoleManager module itself
	for _, m in Ops do
		if m.bind then
			m.bind(opCtx)
		end
	end
	Players.PlayerRemoving:Connect(Mechanics.PlayerRemoving)
	Players.PlayerAdded:Connect(watchAbsorb) -- hook op "absorb": damage taken heats the caster's counter
	for _, player in Players:GetPlayers() do
		watchAbsorb(player)
	end
	Players.PlayerAdded:Connect(watchTaken) -- hook op "grow" (hook.taken): damage taken fills the caster's rage
	for _, player in Players:GetPlayers() do
		watchTaken(player)
	end
	if isStudio then
		local bridge = ServerStorage:FindFirstChild("AbilityMechanicsStudioBridge") or Instance.new("BindableFunction")
		bridge.Name = "AbilityMechanicsStudioBridge"
		bridge.OnInvoke = function(command, args)
			return Mechanics.Test(command, args)
		end
		bridge.Parent = ServerStorage
	end
	require(script.TestGrant).Start(bound) -- Studio-only owner test grant, session-only; off with ReplicatedStorage AbilityTestGrant = false
end

-- ── Studio test entry points ─────────────────────────────────────────────────────────────────────
-- Command-bar and MCP code runs in a separate VM, so fixtures call
--   game.ServerStorage.AbilityMechanicsStudioBridge:Invoke(command, args)
-- from the Play server, which forwards here. Never available in a live server.

local function playerFor(args)
	if args and args.userId then
		return Players:GetPlayerByUserId(args.userId)
	end
	return Players:GetPlayers()[1]
end

local function enemySnapshot(enemy, now)
	local status = Enemies.StatusOf(enemy, now)
	return {
		id = enemy.id,
		guardian = enemy.guardian,
		hp = enemy.hp,
		maxHp = enemy.maxHp,
		position = enemy.root.Position,
		floor = Geometry.Floor(enemy.root.Position, Geometry.SolidParams()),
		hull = { cframe = enemy.hull.CFrame, size = enemy.hull.Size },
		state = enemy.state,
		status = status,
	}
end

function Mechanics.Test(command, args)
	if not isStudio then
		return nil
	end
	args = args or {}
	local now = Workspace:GetServerTimeNow()
	if command == "fixture" then
		local player = playerFor(args)
		player:SetAttribute("AbilityFixtureKit", args.kit)
		player:SetAttribute("AbilityFixturePet", args.pet)
		player:SetAttribute("AbilityFixturePetKit", args.petKit)
		player:SetAttribute("AbilityFixtureHold", args.hold)
		return { kit = args.kit, pet = args.pet, hold = args.hold }
	elseif command == "cast" then
		-- args = { kit = "T00", row = "T00.E" | variant = "Verb:Push" | slot = "E", aim = Vector3?, pet = species?,
		--          ignoreCooldown = true?, userId? }
		local player = playerFor(args)
		local state = host.sessions[player]
		local kit = Kits.Get(args.kit or "T00")
		if not (player and state and kit) then
			return { error = "no player, session or kit" }
		end
		local row = (args.row and kit.byId[args.row]) or (args.variant and Kits.Variant(kit, args.variant)) or (args.slot and Kits.Row(kit, args.slot))
		if not row then
			return { error = "no such row" }
		end
		local root, petTarget
		if args.pet then
			root = state.pets[args.pet]
			if not root then
				return { error = "pet not on the team" }
			end
			petTarget = root.target
		else
			root = Enemies.Character(player)
			if not root then
				return { error = "no avatar" }
			end
		end
		local verdict = accept({
			player = player, state = state, row = row, kit = kit, root = root, now = now,
			fromPet = args.pet ~= nil, petTarget = petTarget, aim = args.aim, at = args.at, ignoreCooldown = args.ignoreCooldown,
		})
		local cast = verdict.cast
		return {
			kind = verdict.kind,
			reason = verdict.reason or (verdict.payload and verdict.payload.reason),
			move = verdict.payload and verdict.payload.move or (verdict.detail and { reason = verdict.detail.reason, requested = verdict.detail.requested, legal = verdict.detail.legal }),
			castId = cast and cast.info.castId,
			beat = cast and cast.beat,
			tempo = cast and cast.timing.tempo,
			windup = cast and cast.timing.windup,
			cooldown = cast and cast.timing.cooldown,
			damage = cast and cast.damage,
			releaseAt = cast and cast.releaseAt,
			contactAt = cast and cast.contactAt,
			tailUntil = cast and cast.tailUntil,
			footprint = cast and Tokens.Describe(cast.footprint),
			hook = cast and cast.hook and next(cast.hook) ~= nil and cast.hook or nil, -- Studio bridge: every op hook (S51 charm, S56 shadow, S52 orbit, L13 mirror, S23 sprout, S40 sequence; H4 footprints for the gate). Batch 4 lead, 2 Dec.
			moveTo = cast and cast.move and cast.move.to,
			acceptedAt = now,
		}
	elseif command == "log" then
		local from = args.from or 1
		local out = {}
		for i = from, #studioLog do
			table.insert(out, studioLog[i])
		end
		return out
	elseif command == "events" then
		local out = {}
		for _, entry in studioEvents do
			if not args.since or entry.at >= args.since then
				if not args.kind or entry.kind == args.kind then
					table.insert(out, entry)
				end
			end
		end
		return out
	elseif command == "clear" then
		table.clear(studioLog)
		table.clear(studioEvents)
		return true
	elseif command == "snapshot" then
		local player = playerFor(args)
		local state = player and host.sessions[player]
		local out = { now = now, enemies = {}, enabled = Kits.Enabled() }
		for _, id in args.enemies or {} do
			local enemy = Enemies.ById(playerFor(args), id)
			if enemy then
				table.insert(out.enemies, enemySnapshot(enemy, now))
			end
		end
		if state then
			out.deadlines = table.clone(state.deadlines)
			out.petDeadlines = table.clone(state.petDeadlines)
			out.lockUntil = state.lockUntil
			local root = Enemies.Character(player)
			out.avatar = root and { position = root.Position, anchored = root.Anchored, immuneUntil = root.Parent:GetAttribute("AbilityImmuneUntil"), guardUntil = root.Parent:GetAttribute("PrismGuardUntil"), health = root.Parent:FindFirstChildOfClass("Humanoid").Health } or nil
			out.pets = {}
			for species, pet in state.pets do
				out.pets[species] = { position = pet.Position, readyAt = pet.readyAt, target = pet.target and pet.target.id, guardUntil = player:GetAttribute("PetGuardUntil" .. species), immuneUntil = player:GetAttribute("PetImmuneUntil" .. species) }
			end
			out.hooks = {}
			for _, key in { "avatar", table.unpack(teamOf(player)) } do
				out.hooks[key] = Hooks.Snapshot(Hooks.For(player, key), now)
			end
		end
		out.active = 0
		for _ in casts do
			out.active += 1
		end
		return out
	elseif command == "hooks" then
		local player = playerFor(args)
		return Hooks.Snapshot(Hooks.For(player, args.caster or "avatar"), now)
	elseif command == "resetCombo" then
		local player = playerFor(args)
		combos[player] = nil
		return true
	elseif command == "clearHooks" then
		Hooks.Clear(playerFor(args))
		return true
	elseif command == "query" then
		-- args = { footprint = spec, anchors = {caster=..., target=...}, direction, ids = {...} }: pure query.
		local fp = Footprints.Place(args.footprint, args.anchors, args.direction or -Vector3.zAxis, args.route, Geometry.SolidParams())
		local list = {}
		for _, id in args.ids or {} do
			local enemy = Enemies.ById(playerFor(args), id)
			if enemy then
				table.insert(list, enemy)
			end
		end
		local hits = {}
		for _, hit in Footprints.Query(fp, list, Geometry.SolidParams()) do
			table.insert(hits, hit.enemy.id)
		end
		return { footprint = Tokens.Describe(fp), hits = hits }
	elseif command == "kit" then
		local kit = Kits.Get(args.kit or "T00")
		local rows = {}
		for id, row in kit.byId do
			rows[id] = { slot = row.slot, index = row.index, tempo = row.tempo, tier = row.tier, reach = row.reach, archetype = row.archetype, token = row.footprint and row.footprint.token, beats = row.beats and #row.beats, variant = row.variant }
		end
		return { id = kit.id, rows = rows, hook = kit.hook and kit.hook.description }
	end
	return nil
end

-- ── Ops/ README (coordinator ruling #3751, package 2) ──────────────────────────────────────────────────────────────
-- Every hook op from batch 4 on is a child ModuleScript Ops/<op>.luau of this module (Ops is a Folder). The loader below
-- requires every ModuleScript child of Ops once, when this module is required, and keys it by `name`. Adding an op is a
-- new file and no edit to this file. A module that fails to load is skipped with a warning; its op stays inert. Shape
-- (every field optional; other fields are free for the module's own use):
--   return {
--     name = "<op>", -- matches { op = "<op>" } in a row's (or M1 beat's) hookOps; default: the module's Name
--     accept = function(ctx, cast, op, now, tailUntil) end, -- returns a new tailUntil (number) or nil
--     part = function(ctx, cast, part, op, partResults, now, params) end, -- returns truthy when Hooks state changed
--     tail = function(ctx, cast, op, now) end,
--     tick = { [objectKind] = function(ctx, state, object, at) end },
--     taken = function(ctx, player, casterKey, kit, op, damage, now) end,
--     bind = function(ctx) end, -- once, at Mechanics.Bind, when ctx is complete (host included)
--   }
-- Seams, in the order they fire for one cast; each is inert unless the cast's row names the op:
-- 1 accept: in accept(), once per op entry of the row, hookOps order (op.part ignored). Fires after the footprint is
--   placed and scaled (runWound: spend `scale`, gain at "accept"/"idle"; runGrow; runStretch), after the timeline and
--   cooldowns, and after the cast table is built; BEFORE runSpend (spend damagePerStack), runSpendVerb and every other
--   acceptance runner (absorb, foresight, echo, shadow, markBonus, crit, lens, stage, balance, charm, orbit,
--   airtime, mirror, fold) and before CastAccepted. cast.damage is not committed yet (cast.fullDamage = cast.damage
--   follows runSpend and runForesight). setHook values set here ride on CastAccepted (abilityKit.hook.<name>). Return a
--   number to move the tail (cast.tailUntil follows). cast carries info (castId, zone, zoneGeneration, ...), owner, row,
--   spec, kit, kitId, fromPet, pet, casterKey, bodySpecies, unit, damage, timing, origin, casterFloor, direction,
--   releaseAt, contactAt, tailUntil, footprint, parts, hooks, hook, target, generations, beat; cast.hookLog is created
--   on first use (cast.hookLog = cast.hookLog or {}). An op may set part.held = true here to defer that part's contact
--   damage to its own part seam: contact() then queries nothing for it (no contact damage, no hit verbs; the part
--   seam still fires with empty partResults). Sweeping parts (part.sweep) ignore `held`.
-- 2 part: in runHookOps after each damaging part's contact (damage, hit verbs, markBonus verb, ricochet, caster-side
--   Burn / ground Mark), once per op entry whose module has `part`, in hookOps order among init's own ops; `part = n`
--   on the op limits it to MULTI part n. partResults holds this part's results (append yours); params is
--   Geometry.SolidParams(). Return truthy to publish the Hooks state (one Hooks.Publish per part). A name init already
--   handles never reaches this seam (gain, plant, relay, jinx, detonate, cover, lens, field, balance, near); pick a new
--   name, also distinct from init's acceptance ops (spend, echo, absorb, foresight, shadow, markBonus, crit,
--   airtime, wound/grow/stretch, ricochet).
-- 3 tick: Hooks.StepTicks (each Step) for a planted object (Hooks.Plant(cast.hooks, { kind, tick = interval, lifetime,
--   ... }, now)) whose kind a module lists, once per due tick. Objects with slowField, orbit, cover or charm keep their
--   own ticks; use a kind only your op plants (never "Burn").
-- 4 tail: once per cast, in Step on the first frame with now >= cast.tailUntil after the cast resolved (its last part
--   landed). A canceled cast fires it at once from cancel(), with cast.canceled = the reason.
-- taken (no cast): damage the caster takes, while the switch is on: the avatar's Humanoid health drop while its manual
--   kit is migrated, a team pet's PetHP<id> drop (down to 0 included) for that pet's kit. Called after takenGain (S49
--   gain at "taken") with the kit's first op entry of each name whose module has `taken` (rows, M1 beats, variants).
-- ctx (built once below): Hooks, Verbs, Enemies (Candidates, Stun, Slow, ...), Footprints (Query, Place, AimPoint),
--   Movement (= CasterMovement: Plan, Begin, Finish, ...), Tokens (Place, OverlapsBox, Contains, Describe), Events
--   (VerbTarget, Hit, ...), Geometry, Targeting, Kits, Tuning, Combos, Tempo, Starters, Mechanics, Ops; host (bound by
--   PetCombatManager: sessions, roles, fxRemote, apply, nextCastId) and PetRoles (= host.roles, the PetRoleManager
--   module) from Bind; isStudio, UP, NO_CRIT, PET_MOVE_RADIUS, studioLog, record(list, entry, cap), flat(v),
--   summarizeHits(results), teamOf(player), logEvent(kind, payload). Events: setHook(cast, name, value),
--   send(cast, kind, payload), emitVerb(cast, verb, targets, origin, now, partIndex, extra) (a CastVerb),
--   pulse(cast, part, now, point, targets, extra) (a CastPulse). Damage: applyDamage(cast, now, enemy, point, damage, tag)
--   (alias strike; candidates(cast) = Enemies.Candidates(cast.owner, cast.info.zone, cast.generations), the caster's zone).
--   Runners: gain(cast, counter, amount, now) (per-part gain, logged; return truthy to publish), takenGain(player,
--   casterKey, kit, damage, maxHealth) (gain at "taken"), absorbGain, spend = runSpend(cast, ops, now) -> damage factor,
--   spendVerb = runSpendVerb, plant = plantMany(cast, part, op, points, now, params), plantPoints(part, op, partResults),
--   pathPoints(cast, part, op), detonate = detonatePlanted(cast, part, op, partResults, now, params), field =
--   plantField(cast, part, op, now, params, partResults), markBonus = runMarkBonus(cast, ops, now), markBonusMark(cast,
--   enemy, now), scaleFootprint(fp, scale, params, centre), clipLanes(fp, spec), rephase(parts), buildParts.
--   Helpers: SolidParams() and Floor(position, params) (Geometry), ZoneOf(player) -> zone, zoneGeneration (the
--   caster's session), PivotHeight and MaxHealth (Tuning), Enabled() (the switch).
-- Moved here by package 2 (logic unchanged; init calls their other fields at the old places): fold, stage, charm, sleep,
--   orbit, mirror.
-- Worked example, Ops/spark.luau: { op = "spark", share = 0.2, radius = 6 } on a row. After each part, every enemy the
-- part hit sparks a D-S disc at its feet that strikes every enemy of the caster's zone inside it (no cap; a spark's
-- results join partResults, so later ops in the row see them):
--   return {
--     name = "spark",
--     part = function(ctx, cast, part, op, partResults, now, params)
--       local hit = {}
--       for _, r in partResults do hit[r.enemyId] = true end
--       local candidates = ctx.candidates(cast)
--       local found = 0
--       for _, enemy in candidates do
--         if hit[enemy.id] then
--           local fp = ctx.Tokens.Place({ token = "D-S" }, { caster = enemy.root.Position }, cast.direction)
--           fp.radius = op.radius or 6
--           for _, f in ctx.Footprints.Query(fp, candidates, params) do
--             local r = ctx.applyDamage(cast, now, f.enemy, f.point, cast.fullDamage * (op.share or 0.2), "spark")
--             if r then table.insert(partResults, r); found += 1 end
--           end
--         end
--       end
--       cast.hookLog = cast.hookLog or {}
--       table.insert(cast.hookLog, { op = "spark", part = part.index, hits = found })
--       return false -- no Hooks state changed
--     end,
--   }
opCtx.Hooks, opCtx.Verbs, opCtx.Enemies, opCtx.Footprints, opCtx.Movement = Hooks, Verbs, Enemies, Footprints, Movement
opCtx.CasterMovement, opCtx.Tokens, opCtx.Events, opCtx.Geometry, opCtx.Targeting = Movement, Tokens, Events, Geometry, Targeting
opCtx.Kits, opCtx.Tuning, opCtx.Combos, opCtx.Tempo, opCtx.Starters = Kits, Tuning, Combos, Tempo, Starters
opCtx.Mechanics, opCtx.Ops, opCtx.isStudio, opCtx.UP, opCtx.NO_CRIT = Mechanics, Ops, isStudio, UP, NO_CRIT
opCtx.PET_MOVE_RADIUS, opCtx.studioLog, opCtx.record, opCtx.flat = PET_MOVE_RADIUS, studioLog, record, flat
opCtx.summarizeHits, opCtx.teamOf, opCtx.logEvent, opCtx.setHook = summarizeHits, teamOf, logEvent, setHook
opCtx.send, opCtx.emitVerb, opCtx.pulse, opCtx.applyDamage, opCtx.strike = send, emitVerb, pulse, applyDamage, applyDamage
opCtx.candidates = function(cast)
	return Enemies.Candidates(cast.owner, cast.info.zone, cast.generations)
end
opCtx.gain = function(cast, counter, amount, now)
	local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
	local value = Hooks.Add(cast.hooks, counter, amount or 1, rules[counter], now)
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "gain", counter = counter, value = value })
	return value
end
opCtx.takenGain, opCtx.absorbGain, opCtx.spend, opCtx.runSpend = takenGain, absorbGain, runSpend, runSpend
opCtx.spendVerb, opCtx.plant, opCtx.plantMany, opCtx.plantPoints = runSpendVerb, plantMany, plantMany, plantPoints
opCtx.pathPoints, opCtx.detonate, opCtx.field, opCtx.markBonus = pathPoints, detonatePlanted, plantField, runMarkBonus
opCtx.markBonusMark, opCtx.scaleFootprint, opCtx.clipLanes = markBonusMark, scaleFootprint, clipLanes
opCtx.rephase, opCtx.buildParts = rephase, buildParts
opCtx.SolidParams, opCtx.Floor, opCtx.Enabled = Geometry.SolidParams, Geometry.Floor, Mechanics.Enabled
opCtx.PivotHeight, opCtx.MaxHealth = Tuning.PivotHeight, Tuning.MaxHealth
opCtx.ZoneOf = function(player) -- the caster's current zone and its generation (nil before Bind or without a session)
	local session = host and host.sessions[player]
	if session then
		return session.zone, session.zoneGeneration
	end
	return nil, nil
end

local opsFolder = script:FindFirstChild("Ops")
for _, child in if opsFolder then opsFolder:GetChildren() else {} do
	if child:IsA("ModuleScript") then
		local ok, m = pcall(require, child)
		if not ok or type(m) ~= "table" then
			warn("[AbilityMechanics] Ops/" .. child.Name .. " skipped: " .. tostring(m))
			continue
		end
		local name = m.name or child.Name
		if Ops[name] then
			warn("[AbilityMechanics] Ops/" .. child.Name .. " skipped: op " .. name .. " is already loaded")
			continue
		end
		Ops[name] = m
		for kind, fn in m.tick or {} do
			opTicks[kind] = fn
		end
		opTaken[name] = if m.taken then true else nil
	end
end

return Mechanics
