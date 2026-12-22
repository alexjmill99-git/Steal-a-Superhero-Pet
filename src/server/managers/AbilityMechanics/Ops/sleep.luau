-- Ops/sleep.luau: hook op "sleep" (S51 Crownfang F, batch 3). init calls step() from Mechanics.Step; the sleepers are put
-- down through the part seam.
-- Moved verbatim from AbilityMechanics/init.luau by package 2 (coordinator ruling #3751); the logic is unchanged.
-- The shared init names it uses are bound from ctx by bind(ctx) when Mechanics.Bind runs (README: init's loader).
local Enemies, isStudio, record, studioLog

local function bind(ctx)
	Enemies, isStudio, record, studioLog = ctx.Enemies, ctx.isStudio, ctx.record, ctx.studioLog
end

-- Hook op "sleep" (S51 Crownfang F, "Stun, long. Any hit wakes them"; batch 3, approved by the batch 3 lead 1 Dec):
--   { op = "sleep", duration }  after the part's own Stun verb, every non-guardian enemy the part hit stays stopped
--   until now + `duration` (Enemies.Stun, past the Stun verb's 2 s clamp; EnemyStatus "Sleep") and wakes at once
--   when its health drops below what it had when it fell asleep, from any source, unless a later stun has extended
--   it since. Guardians keep the Stun verb's Flinch and Stagger only. The sleeper check returns at once while nobody
--   sleeps. Inert for any kit without the op.
local sleepers = {} -- [enemy] = { generation, hp, untilAt, castId }

local function sleepHits(cast, op, partResults, now)
	local byId = {}
	for _, enemy in Enemies.Candidates(cast.owner, cast.info.zone, cast.generations) do
		byId[enemy.id] = enemy
	end
	local count = 0
	for _, result in partResults do
		local enemy = byId[result.enemyId]
		if enemy and not enemy.guardian and enemy.hp > 0 then
			local generation = cast.generations[enemy.id] or enemy.generation
			local r = Enemies.Stun(enemy, generation, op.duration or 4, now, "Sleep")
			if r then
				sleepers[enemy] = { generation = generation, hp = enemy.hp, untilAt = r.untilAt, castId = cast.info.castId }
				count += 1
			end
		end
	end
	cast.hookLog = cast.hookLog or {}
	table.insert(cast.hookLog, { op = "sleep", sleeping = count, duration = op.duration or 4 })
	return false
end

local function stepSleepers(now)
	if next(sleepers) == nil then
		return
	end
	for enemy, s in sleepers do
		if enemy.generation ~= s.generation or enemy.hp <= 0 or enemy.respawnAt or now >= s.untilAt or enemy.stunUntil ~= s.untilAt then
			sleepers[enemy] = nil
		elseif enemy.hp < s.hp then
			sleepers[enemy] = nil
			enemy.stunUntil = now -- EnemyService's own status step clears the stun and its EnemyStatus attributes next tick
			if isStudio then
				record(studioLog, { kind = "SleepWake", castId = s.castId, enemy = enemy.id, at = now, hp = enemy.hp, slept = s.hp }, 400)
			end
		end
	end
end

return {
	name = "sleep",
	bind = bind,
	step = stepSleepers, -- Mechanics.Step: wakes hurt sleepers
	part = function(_ctx, cast, _part, op, partResults, now)
		sleepHits(cast, op, partResults, now)
		return nil
	end,
}
