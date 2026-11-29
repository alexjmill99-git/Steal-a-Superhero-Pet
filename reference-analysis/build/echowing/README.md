# Echowing implementation handoff

For the current gameplay implementation and pet art, use the [team combat guide](../production/06-pet-combat-and-abilities.md) and [model guide](../production/03-pet-models-rigs-and-animation.md). This packet also preserves earlier paired-cast studies. Echowing can be a primary or support. Every manual cast originates at the avatar. Echowing independently casts unlocked specials and uses its own MB1 between them.


Build S02 as one playable vertical slice. A new player chooses Echowing, sees it follow, places it in a specific pen place, leaves it earning, fights alone, equips it again and fights alongside it. The same bat, current evolution level and trained Power must survive that trip. A worker can implement the following orders independently against their named inputs. The last order exercises them together.

| Order | Owns | Start from | Deliver to the next worker |
| --- | --- | --- | --- |
| 1 · Roles and income | Server collection record, starter grant, pen transactions, load/save, elapsed earnings | [Role contract and numeric fixtures](roles-and-motion.md) | A committed role snapshot and revision. Test grant, move, retry, evolve and rejoin with the renderer disconnected. |
| 2 · Bat and pen | Night Signal rig adapter, ten invisible anchors on each existing plot, follower, dodge, transfer animation | [Rig, coordinate frames and motion](roles-and-motion.md) | One streamed visual per owner/species with working sockets. Accept role snapshots and timestamped cast cues. Demonstrate the gate picker and binder against order 1. |
| 3 · Fighting | Server inputs, target queries, clocks, damage, kill credit, combat HUD adapter | [Combat contract and fixtures](combat.md) | Cast acceptance, impact and rejection payloads usable with no rig loaded. Use a 12-HP Yard enemy and the existing Yard Custodian encounter specification. |
| 4 · Ability effects | Original effect shapes, avatar and bat animation, sound, full and reduced presentations for all five inputs | [Effects score and asset recipes](effects.md) | Play each move from a recorded order-3 payload. Hand back clips of cast, hit, miss, wall, solo and warning overlap. Then connect the identical renderer to live messages. |
| 5 · Integration review | Input through HP, wallet, cooldown, visible pet and evidence | [Studio acceptance run](acceptance.md) | Side-by-side captures, combat and economy ledgers, frame times, failing cases and fixes. Owner reviews the result. |

Orders 2–4 can start from the examples while order 1 lands. Only order 1 writes collection state. Only order 3 damages targets. Only the client renders cosmetic geometry. The consumer handling an incoming revision replaces its previous view of that role. Multiple clients watching a bat see the same cast decision.

### Integration ownership

Use these proposed module boundaries if the equivalent component is still missing at implementation time. Extend an existing production owner when one has already landed.

* **Order 1** owns `src/server/managers/PetRoleManager.luau`, the gameplay profile adapter and the published role snapshot. Author the shared species record in `src/shared/Pets/Echowing.luau`. Provide level, count, serving role and income to the UI. Keep review-only seed data in its existing client module.
* **Order 2** owns `src/client/controllers/PetController.luau`, the renderable bat template, socket resolver and pen view/binder role bindings. Expose a read-only lookup by owner and species plus a timed pose command to order 4. Order 2 owns the pen interaction in the existing world. Reuse the server's plot ownership attribute.
* **Order 3** owns `src/server/managers/PetCombatManager.luau`, bat move rows in the shared record, reliable cast messages under the existing shared Net tree, input dispatch and the live HUD cooldown path. Publish deadlines on a shared server-time scale. Use reliable discrete cast and impact events; client interpolation supplies flight frames. Do not replicate a moving projectile or send per-particle updates.
* **Order 4** owns `src/client/controllers/EchowingEffects.luau`, the reusable effect primitives and local audio. Consume the socket lookup, pose command and cast messages. Keep asset bindings and quality tiers together. Order 5 wires manager/controller registration once, stages the fixture and returns native evidence.

### Evidence and decisions

| Status | Evidence | Instruction for this build |
| --- | --- | --- |
| Owner | [Pet decisions](../../14-superhero-pets.md) | The current primary casts autonomously, circles its enemy and has its own HP. The paired choreography and test results in this packet describe the earlier build. Use the [current combat specification](../02-world-combat-and-content.md#4-player-and-primary-pet-combat) for actors, origins and timers. |
| Observed | C 00:20.9–00:55.7, 00:58–00:59, 01:36–01:44. [Placement](../../evidence/species-placement.jpg) · [Evolution](../../evidence/evolve-copy-counts.jpg) | Preserve the single relocated earner, the reversible change in total and the level/count split. |
| Observed | Pet 00:06.25, 00:15.50, 01:06, 01:15. [Comparison frames](../../evidence/pet-follow-fight-and-pen.jpg) | Match the readable daylight between bodies, the flanking view at a large enemy and the view into the pen from the trainer. This is the separate companion recording. |
| Observed | A 05:42–05:46. Bright close crescent, thin tilted rim, hot central flash, enemy and red warning share a moving shot. A continuous white player glow/trail is also present. [Combat sequence](../../evidence/slugger-in-combat.jpg) | Author the bat's crescent, pressure ridges and hit accent separately. Keep the floor warning visible during their overlap. |
| Observed | C 02:30–02:38.5. F first shows 6.7, E shows 25, R first shows 8.7 in the half-second HUD sample. E has crossing fine curves, then thick luminous bands and a thinning rim. R has a low perimeter, high crossing arcs, inner marks and a staggered fade. [HUD](../../evidence/slugger-cooldowns.jpg) · [E](../../evidence/slugger-e-phases.jpg) · [R](../../evidence/slugger-r-phases.jpg) | Use working base cooldowns E 25, F 7 and R 9 seconds. These are inferred baselines for the measured loadout. The reference's hidden cooldown modifiers are open. |
| Proposal | [Release catalog](../04-release-catalog.md) · [Family geometry](../02-world-combat-and-content.md) | Use Night Signal as the working rig, the two existing binder names and the authored F/R/Q names below. The dimensions, trajectories, damage coefficients, fifth move, colors, audio and choreography in this packet are implementation decisions for Echowing. Workers build these defaults directly. |

**Playable implementation.** The current Studio place runs the starter, pen and binder transactions, equipped follower, Yard encounters, live hotbar and five ability renderers. The runtime uses `ReplicatedStorage.EchowingNet` for role and cast messages. The skinned Night Signal rig is `ReplicatedStorage.EchowingRig`. See the [native Play results](studio-review.md) for measurements and outstanding comparisons. For missing source behavior, use the [recording request](../../parity/open-questions.md).

**Tuning later.** Change a rule or a measured baseline in its owning document and the corresponding fixture in the same change. Colors, counts and phase timing live in the effects score. Reusable production and review instructions live in the [pet-ability-build skill](../../../.agents/skills/pet-ability-build/SKILL.md).
