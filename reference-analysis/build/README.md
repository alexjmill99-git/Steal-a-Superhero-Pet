# Build Steal a Superhero Pet from first join to release

Start with the [production implementation manual and chronological phase index](production/README.md). The [ten-zone World 1 ledger](production/world-one-content-ledger.md) identifies every required zone and boss. The [earlier world-first reviews](phases/README.md) supply the four-region milestone measurements and worker briefs.

For the player-facing loop, unlocks, shops, UI and monetization in one place, start with the [high-level game overview](00-game-overview.md). For measured timing and the original World 1 progression, use the [fresh account and boss ladder](../17-fresh-world-one-progression.md).

**Choose one of three superhero pets. Train together, steal a pet pack from a boss, and choose whether to carry it farther or take it home.** The primary pet supplies the player's moves and joins every combat input. Banking and opening packs expands the collection. At home, choosing which species fights and which earn in the pen changes both the next expedition and the forecast on leaving.

The owner's [pet design decisions and reference evidence](../14-superhero-pets.md) apply throughout this guide. Proposed balance numbers, starter species, the training prop and release content can be tuned. When a feature is intended to match the original and the footage cannot settle it, ask the owner for the relevant recording. [Project instruction](../../AGENTS.md)

## Production documents

| Build area | Guide |
| --- | --- |
| Shared Power, training prices, health, rewards, soft currency, banking, duplicates, evolution, rebirth and free campaign pacing | [01 · Progression and collection](01-progression-and-collection.md) |
| Map dimensions and population, pen layout, four guardian encounters, individual large-area powers, pet casting and multiplayer credit | [02 · World and combat](02-world-combat-and-content.md) |
| World 1 enemy rigs, mob and guardian abilities, measured nameplates and Play verification | [Agent handoff](phases/09-enemy-implementation-handoff.md) · [Wardrobe](phases/08-enemy-rig-buildouts.md) · [Nameplate measurements](phases/10-enemy-ui-measurements.md) · [All enemy abilities](phases/11-mob-and-boss-abilities.md) |
| Three-starter selection, superhero pet silhouettes, input, accessible HUDs, alerts, pack reveals and original art/audio | [03 · Interface and art](03-interface-and-restyle.md) |
| Proposed 77-species catalog, starter signatures, base earning rates, gameplay coefficients, pack distributions and collection milestones | [04 · Release catalog](04-release-catalog.md) |
| All 77 model briefs, credited animal photographs, ability inspirations, special-effect choreography and evolution portraits | [Companion art and ability atlas](pet-atlas/README.md) |
| Shop, gifts, receipt-driven offers, daily rewards, codes, leaderboards and live operations | [05 · Commerce and social systems](05-commerce-social-and-liveops.md) |
| Roblox place setup, profile records, request validation, staging, launch and rollback | [06 · Engineering and release](06-engineering-and-release.md) |
| Echowing worker assignments, pet roles, live hit resolution and layered sonic effects | [Bat implementation packet](echowing/README.md) |
| Original references | [Index](../README.md) · [Three expeditions](../02-viewing-log.md) · [Higher-level training](../12-second-recording.md) · [Offline income](../13-exit-and-offline-income.md) · [Successful fusion and manual placement](../15-duplicate-placement-and-evolution.md) · [Pass listing](../evidence/passes-listing.png) · [Pet footage](../14-superhero-pets.md) |

## Follow one player through the release build

1. **First partner.** Enter a personal home plot and choose one free starter. See each original creature and its superpower before choosing. The selected species becomes the player's first discovery and equipped primary. Store the selection so a reconnect cannot grant another starter. The other two species remain collectible.
2. **Shared training.** Use the station beside the pen. The player sees one Power value and their progress toward the next level. The current world uses a deadlift platform for the repeating training interaction. Teach alternating basic attacks on normal mobs. Reaching Level 10 through fighting, training or the free +5K step advances the same guardian objective.
3. **First theft and return.** Read a guardian's telegraph, dodge with the avatar, attack with the primary pet and claim an earned pack from the boss chest. Both owner and pet participate in a coordinated special on one cooldown. The boss targets the avatar, and the pet's dodge is visual. Take the smaller home exit and bank the pack.
4. **First opening and income.** Tear the wrapper, reveal three pet cards, collect and equip. Power, level and level progress carry across the change. Assign a spare eligible species to the pen. Its model, rate label and wallet show what it contributes. Upgrade the training station and claim the first health, speed, aura and daily benefits.
5. **A riskier expedition.** Carry past an available home exit, fight a deeper guardian and decide whether to press on. Bank two packs on one trip and deliberately lose three on another. The player can decline recovery and resume with owned species, saved progress and pen income. Each participant's packs belong to that participant.
6. **Improve a loadout.** Take an earner out of the pen for its combat kit. Reproduce the original $109/s → $71/s loadout change. Accumulate duplicate pet cards, preview an evolution, and see both resulting income and combat changes. Opening duplicates increases copy count while lifetime species discovery stays stable.
7. **Finish World 1 and replay.** Clear ten distinct guardians across ten playable zones. The Rime clear opens zone five, the fifth win unlocks the shrine cue and the tenth completes the Worlds checklist. Repeated bosses still earn personal loot. The remaining source recording must establish the final reward and actual World 2 transfer. [World 1 build and capture requirements](production/world-one-content-ledger.md)
8. **Leave and return.** Show the departing player a forecast based on the assigned pen earners. Settle the actual absence once on rejoin, restore the pen and primary, and show daily eligibility separately. Ten percent of durable earning rate and a 24-hour cap are working figures until a source payout is recorded.

## Release boundaries

Ship one primary pet. The primary reflects input. Future second and third slots will cast their own abilities autonomously. Enemy aggression and incoming damage belong to player avatars. Pets have no health or knockout loop. Manually sending the primary to the pen leaves the fighting slot empty. In our game, an owner who travels alone retains the last kit and deals 75% damage. This extends the owner's solo rule to the voluntary empty slot seen in the reference. Visitors can see pets in other players' pens. All expedition theft is from bosses.

The duplicate test verifies one role per species. Slugger ×6 moves between holders, then between its holder and the fighting slot. **Evolve** requires five total copies, advances the species level and reduces its count by four. A paid level preserves the count. Both routes update an assigned resident's rate in place. [Placement, evolution and unlock evidence](../15-duplicate-placement-and-evolution.md)

## Definition of finished

An unaided touch player can choose a partner, perform a coordinated cast, dodge a guardian, bank a pack and deploy a pet for cash. A player who declines every offer can clear the ten World 1 regions and ten guardians. The same profile survives switching pets, interrupted reveals, death, rebirth and rejoin with a consistent collection and wallet. Two players can fight together and both understand who earned each reward. The [production release runbook](production/10-production-and-release.md) specifies how to verify each outcome.
