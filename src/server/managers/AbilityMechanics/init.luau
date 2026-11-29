-- Pet ability overhaul, package 2: server combat mechanics for migrated kits.
-- Design: reference-analysis/build/production/pet-ability-overhaul.md ("Scale by slot", "Footprint tokens",
-- "Mechanics", "Delivery archetypes", law 10). Seams: pet-ability-overhaul/foundation-interfaces.md.
--
-- Gate: a cast runs here only when ReplicatedStorage.AbilityOverhaul == true AND its kit is migrated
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
local Footprints = require(script.Footprints)
local Verbs = require(script.Verbs)
local Movement = require(script.CasterMovement)
local Combos = require(script.Combos)
local Tempo = require(script.Tempo)
local Hooks = require(script.Hooks)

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
local casts = {} -- castId -> migrated cast
local combos = {} -- [player] = { [casterKey] = combo state }
local studioLog = {} -- Studio only: one record per resolved, canceled or rejected migrated cast
local studioEvents = {} -- Studio only: every migrated event sent

local UP = Vector3.yAxis
local OBSERVER_DISTANCE = 180 -- derived: same audience rule as PetCombatManager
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

local function audienceFor(player, origin, aim)
	local audience = {}
	for _, observer in Players:GetPlayers() do
		local nearby = Enemies.Character(observer)
		if observer == player or (nearby and ((nearby.Position - origin).Magnitude <= OBSERVER_DISTANCE
			or (aim and (nearby.Position - aim).Magnitude <= OBSERVER_DISTANCE))) then
			table.insert(audience, observer)
		end
	end
	return audience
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
		if op.op == "spend" then
			local stacks = Hooks.Take(cast.hooks, op.counter, now)
			factor *= 1 + stacks * (op.damagePerStack or 0)
			cast.hookLog = cast.hookLog or {}
			table.insert(cast.hookLog, { op = "spend", counter = op.counter, stacks = stacks, factor = 1 + stacks * (op.damagePerStack or 0) })
		end
	end
	return factor
end

-- Hook op "echo" (S13 Haildrum, Rhythm): when `counter` has reached `need`, take it and repeat every damaging
-- part once, `delay` s later, for `share` of its damage. Echo parts are later phases and carry echo = true.
-- Returns the cast's new tailUntil. Inert for any kit without an echo op.
local function runEcho(cast, ops, now, tailUntil)
	for _, op in ops or {} do
		if op.op == "echo" and Hooks.Value(cast.hooks, op.counter, now) >= (op.need or 1) then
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

-- ctx = { player, state, request?, row, kit, root (avatar HRP or pet record), now, fromPet, petTarget?,
--         aim? (Studio: forced horizontal direction), ignoreCooldown? (Studio fixtures) }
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
	local enemies = Enemies.Candidates(state.zone)
	local generations = {}
	for _, enemy in enemies do
		generations[enemy.id] = enemy.generation
	end
	local reach = spec.reach or row.reach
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
	if spec.movement then
		move = Movement.Plan(spec.movement, {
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
	local footprint = Footprints.Place(spec.footprint, anchors, direction, route, params)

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
	local audience = audienceFor(player, position, aimPoint)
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
	}
	cast.damage *= runSpend(cast, spec.hookOps, now)
	cast.fullDamage = cast.damage -- committed at acceptance; every part takes its share of this
	tailUntil = runEcho(cast, spec.hookOps, now, tailUntil)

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
		})
	end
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
	cast.kitInfo = kitInfo
	casts[castId] = cast

	-- `kit` stays the species string on every cast (BatCombatController compares it to BatKit); the
	-- migrated cast's data rides in Events.KIT_FIELD ("abilityKit"), per the 29 Nov interfaces page.
	local payload = table.clone(info)
	payload[Events.KIT_FIELD] = kitInfo
	local ownerPayload = table.clone(payload)
	ownerPayload.sequence = ctx.request and ctx.request.sequence
	ownerPayload.token = state.token
	ownerPayload.expiresAt = expiry
	ownerPayload.lockExpiresAt = state.lockUntil
	for _, observer in audience do
		host.fxRemote:FireClient(observer, "CastAccepted", if observer == player then ownerPayload else payload)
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
	for index = 5, 1, -1 do
		local row = kit.bySlot[index]
		if row and distance <= row.reach and level >= row.level and now >= (state.petDeadlines[row.id] or 0) then
			local verdict = accept({ player = player, state = state, row = row, kit = kit, root = pet, now = now, fromPet = true, petTarget = target })
			if verdict.kind == "CastAccepted" then
				return true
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

local function cancel(cast, now, reason)
	casts[cast.info.castId] = nil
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
end

local function resolveCast(cast, now)
	casts[cast.info.castId] = nil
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
	cast.damage = damage
	local result = host.apply(cast, now, enemy, point)
	if result then
		if tag then
			result[tag] = true
		end
		table.insert(cast.results, result)
		table.insert(cast.hits, Events.Hit(enemy.id, point, result.damage, result.crit))
	end
	return result
end

local function runHookOps(cast, part, partResults, now, params)
	local spec = cast.spec
	local hooks = cast.hooks
	local rules = (cast.kit.hook and cast.kit.hook.counters) or {}
	local changed = false
	for _, op in spec.hookOps or {} do
		if op.op == "gain" then
			if not op.onHit or #partResults > 0 then
				local value = Hooks.Add(hooks, op.counter, op.amount or 1, rules[op.counter], now)
				cast.hookLog = cast.hookLog or {}
				table.insert(cast.hookLog, { op = "gain", counter = op.counter, value = value })
				changed = true
			end
		elseif op.op == "plant" then
			local at = if op.at == "moveEnd" and cast.move then cast.move.to else part.footprint.origin
			local object = Hooks.Plant(hooks, { kind = op.kind, position = at, lifetime = op.lifetime or 4, castId = cast.info.castId }, now)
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
				for _, hit in Footprints.Query(groundFp, Enemies.Candidates(cast.info.zone, cast.generations), params) do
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
			for _, enemy in Enemies.Candidates(cast.info.zone) do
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
end

local function contact(cast, part, now, params)
	table.clear(cast.applications)
	local candidates = Enemies.Candidates(cast.info.zone, cast.generations)
	local found = Footprints.Query(part.footprint, candidates, params)
	local partResults, hitEnemies = {}, {}
	local damage = cast.fullDamage * part.share
	for _, hit in found do
		local result = applyDamage(cast, now, hit.enemy, hit.point, damage)
		if result then
			table.insert(partResults, result)
			table.insert(hitEnemies, hit)
		end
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
	while running.pass <= sweep.passes do
		local pass = running.pass
		local start = part.at + (pass - 1) * sweep.duration
		if now < start then
			break
		end
		local progress = math.clamp((now - start) / sweep.duration, 0, 1)
		local front = length * progress
		local reached = running.reached[pass]
		for _, hit in Footprints.Query(part.footprint, Enemies.Candidates(cast.info.zone, cast.generations), params) do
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
	verbsOn(cast, part, freshHits, now)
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
	for _, enemy in Enemies.Candidates(cast.info.zone, cast.generations) do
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
	for _, hit in Footprints.Query(node, Enemies.Candidates(cast.info.zone, cast.generations), params) do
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

local function burnTick(_state, object, at)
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
	for _, hit in Footprints.Query(object.footprint, Enemies.Candidates(cast.info.zone, object.generations), params) do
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
	Players.PlayerRemoving:Connect(Mechanics.PlayerRemoving)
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
	if command == "enable" then
		ReplicatedStorage:SetAttribute("AbilityOverhaul", args.on == true)
		return ReplicatedStorage:GetAttribute("AbilityOverhaul")
	elseif command == "fixture" then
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
			local enemy = Enemies.ById(id)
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
			local enemy = Enemies.ById(id)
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

return Mechanics
