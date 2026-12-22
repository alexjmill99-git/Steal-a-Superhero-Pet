-- Tempo classes, slot clocks and the per-slot damage multipliers for migrated kits.
-- Design: pet-ability-overhaul.md ("Mechanics", "Why the current abilities read as the same move").
local Tempo = {}

-- owner: approved 28 Nov. Rapid and Heavy keep damage per minute equal while changing the feel.
Tempo.Classes = table.freeze({
	Rapid = table.freeze({ cooldown = 0.7, damage = 0.7, windup = 0 }),
	Standard = table.freeze({ cooldown = 1, damage = 1, windup = 0 }),
	Heavy = table.freeze({ cooldown = 1.4, damage = 1.4, windup = 0.15 }),
})

-- "Standard keeps today's values". measured: every generated kit uses E 18 s, F 7.8 s, R 11.8 s, Q 30 s
-- (pet-ability-overhaul.md "One clock"). M1: design scale table, 0.45 s per beat.
Tempo.Today = table.freeze({ M1 = 0.45, E = 18, F = 7.8, R = 11.8, Q = 30 })

-- proposal: one tunable damage multiplier per slot, applied to every migrated kit.
Tempo.SlotDamage = { M1 = 1, F = 1, R = 1, E = 1, Q = 1 }

-- OPEN owner decision (pet-ability-overhaul.md, open question 2): bigger footprints either raise clear
-- speed or damage drops to hold it. 0 holds today's damage (clear speed rises with the catch);
-- 1 scales damage by HoldFactor so a typical cast clears at today's speed. One number switches it.
Tempo.AreaCompensation = 0

-- derived: footprint audit 29 Nov (D:\Roblox\SuperheroPets\ability\p2-mechanics\evidence\14-footprint-audit.json).
-- Today's catch divided by the new tokens' catch for an opening cast on a resting World 1 pocket, weighted by
-- each slot's token mix in the roster files: all 30 pockets, 16 approach angles, nearest mob at 0.35/0.6/0.85
-- of today's reach. M1 3.01 -> 3.85, F 3.88 -> 3.93, R 3.37 -> 3.93, E 3.78 -> 3.97, Q 3.96 -> 3.97 enemies.
-- Once a pocket has closed on the avatar the catch is unchanged (measured x0.98-1.07), so scaling by these
-- also slows close fights and single-target boss damage by the same factor.
Tempo.HoldFactor = { M1 = 0.78, F = 0.99, R = 0.86, E = 0.95, Q = 1.0 }

function Tempo.Class(name)
	return Tempo.Classes[name] or Tempo.Classes.Standard
end

function Tempo.Compensation(slot)
	local c = math.clamp(Tempo.AreaCompensation, 0, 1)
	return (1 - c) + c * (Tempo.HoldFactor[slot] or 1)
end

-- spec: the merged row/beat values. Returns the timing and the damage multiplier the cast commits to.
function Tempo.Resolve(spec, slot, tempoName)
	local class = Tempo.Class(tempoName)
	local base = spec.cooldown or Tempo.Today[slot] or 1
	return {
		tempo = if Tempo.Classes[tempoName] then tempoName else "Standard",
		windup = (spec.windup or 0) + class.windup,
		cooldown = base * class.cooldown,
		baseCooldown = base,
		damage = (spec.damage or 1) * class.damage * (Tempo.SlotDamage[slot] or 1) * Tempo.Compensation(slot),
		baseDamage = spec.damage or 1,
	}
end

return Tempo
