---
name: gameplay-build
description: Implement, tune, balance or review gameplay rules and numbers for Steal a Superhero Pet — training, Power and levels, combat, enemies and bosses, packs, pets, evolution, pen income, upgrades, trails, auras, potions, rebirth, carrying, banking and loss, and the tutorial sequence — so rules, numbers and pacing match the reference footage with the project's pet rules applied on top. Use when adding or changing any gameplay rule, curve, price, timer or encounter.
---

# Gameplay build

Rules, numbers and pacing are where the new game is meant to be closest to the reference. They are also where a plausible guess does the most damage, because a wrong constant looks exactly like a right one. Every tuned value carries where it came from.

Follow [reference-parity](../reference-parity/SKILL.md) for finding and citing footage.

## Sources

- [Systems and numbers](../../../reference-analysis/parity/systems-and-numbers.md): readings from the footage, with times.
- [Encounters and combat](../../../reference-analysis/parity/encounters-and-combat.md): enemies, bosses, warnings, the player's kit, feedback.
- [Session logs](../../../reference-analysis/parity/README.md): what happened in what order, for pacing.
- [build/01](../../../reference-analysis/build/01-progression-and-collection.md) and [build/02](../../../reference-analysis/build/02-world-combat-and-content.md): the production rules. Many of their numbers are proposals written before the long recording existed. Where a proposal and a reading disagree, the reading wins and the spec line gets corrected.
- [Pet decisions](../../../reference-analysis/14-superhero-pets.md): the owner's rules. They override the reference.

## Owner rules that override the reference

- The primary grants the player's moves. Every manual basic and special originates from the avatar.
- Each equipped species independently casts unlocked specials and uses its own MB1 between them. The team focuses a living enemy the avatar hits and circles it facing inward. Compare Pet 2 at 01:43–01:50. Outside combat, compare travel with Pet 01:36–01:39.
- Mobs and bosses aim at avatars. A pet can take stray hits inside the same ground warning and attempts physical dodges on a short cooldown. Give each pet its own HP bar. A knockout lasts until the owner returns to their plot and the visible recovery reaches full HP.
- Start with one free primary. Four expensive cash upgrades unlock support positions up to a five-pet team. Only the primary grants the avatar its abilities.
- With no primary equipped the player fights alone with the last kit at 75% damage.
- Stealing means taking a boss's pack. Nothing is taken from other players.
- A pen with roaming pets replaces holders; a training station replaces the bench; evolving replaces fusing.

Everything else follows the reference unless the owner says otherwise.

## Provenance on every tuned value

Put the source beside the value in the config module:

```luau
BenchGainPerRep = 5,        -- ref: fresh 00:52, +5 per rep at bench level 1
FirstUpgradeCost = 250,     -- ref: a 00:24
RespawnSeconds = 100,       -- proposal: no reading yet
SoloDamageScale = 0.75,     -- owner: 14-superhero-pets.md
XpForLevel = curve,         -- derived: fit through the level table in systems-and-numbers.md, levels 1–165
```

Use `ref:` for a value read from footage, `derived:` for one computed from readings (name the readings), `proposal:` for one we chose, and `owner:` for a decision. A value with no tag is a bug. A review can then find every guess by searching for `proposal:`.

## Curves

Fit a formula only through readings, show the residual at each reading, and state the range the readings cover. Beyond that range the curve is a proposal; tag it so. Prefer a lookup table of the readings with interpolation over an elegant formula that misses them. Short-format HUD numbers are rounded (17.6K could be 17,550 to 17,649), so carry that tolerance instead of pretending to more digits.

## Fixtures from the footage

Turn observations into tests that fail when the rule drifts. Each names its recording and time. Examples already established:

- Equipping a pen earner removes exactly its rate from pen income: $109/s becomes $71/s when the $38/s earner goes out to fight (a 08:14).
- Six copies at level 1 evolve to level 2 with two copies left; a paid level keeps the count (c).
- Opening a pack or changing the primary leaves Power, level and level progress unchanged (a 02:48 and 03:34).
- One species has one role however many copies exist.

Add a fixture whenever you rely on a new reading. The parity notes list more, including rebirth and full-carrier behaviour from the long recording.

## Pacing

The session logs give the reference's time to each first: first training gain, first level, first kill, first boss, first pack banked, first pack opened, first earner placed, first upgrade, first rebirth. After a change that touches progression, play ours from a fresh profile along the same route and record the same milestones. Report the two columns and the difference. Note what the recorded player did that bends the comparison (a free Power claim, a potion, a paid boost) and take the same route or say that you did not.

## Encounters

For each enemy and boss, match what the player has to do: the warning's shape, how long it shows before the hit, how big it is against walk speed, and how much of max HP a hit removes at the level the reference player had. Time warnings from sub-second sheets. Then check in play that an unboosted player at the reference walk speed can leave the warning after it appears. Our pets and our effects must not hide a warning. Author every mob and boss cast effect (wind-up, release, impact, decay) in Unreal Engine Niagara through the [game-vfx skill](../game-vfx/SKILL.md#mob-and-boss-attacks-owner-rule), bake it and bind it to the same cast clock as the damage. A native placeholder leaves the move's visual open.

Use the [enemy cast motion and review procedure](../../../reference-analysis/build/vfx-authoring.md#mob-and-guardian-cast-motion) with every roster change. The damage beat, warning expiry and visible contact share the server timestamp. Check the escape edge, split-lane gap or safe ring centre in ordinary combat, at both quality settings, and test a canceled later beat.

## Checks before calling it done

- Server decides grants, damage, prices and timers; the client displays them.
- Death, banking and disconnect each resolve carried packs exactly once.
- Every number shown on a sign, button or card matches what the server charges or pays.
- A fresh profile can reach every reading in the fixtures without a paid step.
- `selene src` passes and the place builds.

Save scratch output under `D:\Roblox\SuperheroPets\`. Claude has a twin of this skill at `.claude/skills/gameplay-build/`; apply edits to both.
