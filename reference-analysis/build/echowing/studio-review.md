# Echowing in Studio Play

Play **Steal a Superhero Pet**, place `80629123213061`. Choose **Echowing** on a fresh save. At the gate of your own pen, use the interaction prompt, select **Place 03**, select the bat and assign it. Open **Pets**, select Echowing and press **Equip** to bring it back. In the Yard, aim at a nearby enemy and use the action bar or the keys below. Level 1 unlocks M1, E and F. Level 3 adds R and level 5 adds Q.

### What happened in the current place

| Trial | Native result |
| --- | --- |
| Fresh starter and pen | The starter choice created one level-1 follower. The gate opened the pen manager. Confirming place 03 changed the serving role from Primary to Pen, the equipped count to 0/1 and the rate from $0/s to $5/s. The binder's Equip action freed place 03, restored the follower and returned the rate to $0/s. The wallet retained its earned cash. [Reference and native interaction frames](../../evidence/echowing-live-roles.jpg) |
| Evolution | Starting with 17 copies at level 1, four uses of Evolve returned level/count pairs 2/13, 3/9, 4/5 and 5/1. The evolved slots use the same cooldown and input path as the starter slots. |
| Common enemy | Four noncritical level-1 basic attacks on a 12-HP Yard enemy gave 12 → 9 → 6 → 3 → 0. Server records attributed the attacks to Player, Bat, Player, Bat. The Yard registered ten common enemies and one 150-HP guardian. |
| Guardian, equipped | At level 5 and 90 Power with criticals disabled, E, F, R and Q reduced the guardian from 150 → 118 → 102 → 86 → 49. Following basics dealt 9 apiece until the final hit clamped to remaining HP. The guardian damaged the avatar during the fight. |
| Guardian, solo | With Echowing in place 03, the same level-5 kit dealt 24, 12, 12 and 28. All four server resolutions carried the solo flag. The level-1 solo E and F also dealt the expected 12 and 6 at 90 Power. |
| Defeat and loot | Finishing the guardian credited one Guardian pack. Opening it through the ordinary role request consumed the pack and changed the bat's copies from 1 to 5. |
| Controls and cleanup | Physical E/F/R/Q key input set all four server deadlines. An E fired into open sky expired in air. Repeating the guardian sequence with reduced effects still resolved all four hits. A client inspection after the tails expired found zero enabled ribbons, lights or visible effect parts. |
| Zone change during cast | Started Q beside the guardian, then moved the avatar out of the Yard during wind-up. The server emitted one canceled resolution with zero targets. |
| Asset checks | The equipped client's mesh URI ended in `82654790096334`. The ability glyph atlas was loaded on the actual HUD ImageLabel. All 11 original cues loaded through native Sound instances in this Studio installation. Published clients use built-in cues unless creator-owned sound IDs are bound. |

Studio tests used ephemeral fixture saves to set Power, copies and evolution, clear cooldowns between takes and disable random criticals. Starter selection, pen management and equip were also exercised directly from their visible controls. The tests used the gameplay cast controller and the encounter server for hit verification.

### Review boundaries

The implementation was saved as **Team Create version 48** and re-opened in Play in the same Studio window. In the final boss take, two basics followed by E, F, R, Q and a final basic changed the guardian's HP from 150 → 141 → 132 → 100 → 84 → 68 → 31 → 22. [Boss and warning comparisons](../../evidence/echowing-live-boss.jpg)

The [paired movie](../../evidence/echowing-live-abilities.mp4) uses the open lawn for the sweep and wide attacks and a lateral shot for F. The [M1 and E sheet](../../evidence/echowing-live-abilities-1.jpg), [F, R and Q sheet](../../evidence/echowing-live-abilities-2.jpg) and [close E detail](../../evidence/echowing-live-e-detail.jpg) retain the source clock and native frame selection. The first native pass lost M1 and F against the grass. The revisions widened the sweep, gave F a two-strand wake, separated the three E release bands and lifted both R trajectories above the ground print. The reference's persistent aura, R's full perimeter and the camera angle still differ from Echowing's paired presentation and forward-only hit sector.

In one final 2948 × 1113 Studio client, a five-cast sequence plus tail clearance yielded 359 render frames with median/p95/p99 **16.66/18.75/19.47 ms**. With reduced effects, 358 frames yielded **16.70/18.90/20.14 ms**. Every third frame was sampled for active ribbon count. Sampled peaks were 313 and 211 respectively. Both runs finished with zero active ribbons, visible effect parts or lights. These are short, single-player desktop measurements.

Recording C shows a locked fifth slot. Q **Overdrive Chorus** is an authored bat ability. To compare the original fifth move, enter *Steal a Superpower!* with level-5 Slugger equipped, show Power, buffs, the ready hotbar and the fifth binding, then cast once into empty space and once at an isolated enemy. Keep the same camera through the fade and capture enemy HP before and after. [Full recording request](../../parity/open-questions.md)

Physical-phone frame time, two-client spectator agreement, production persistence across reconnect and owner visual approval remain open. The [integration acceptance run](acceptance.md) retains the extended device, persistence and lifecycle trials for subsequent releases.
