# Duplicate placement, evolution and the empty fighting slot

[BaseGameReference2.mp4](../BaseGameReference2.mp4) is the 3:12.03 follow-up recorded specifically to test duplicates. Unprefixed times use its clock (C). **Fresh** timestamps use [GameReferenceFresh.mp4](../GameReferenceFresh.mp4). The separately supplied [Passes image](evidence/passes-listing.png) is a storefront source. The earlier 32.67-second yellow-bench recording is [GameReference2.mp4](../GameReference2.mp4).

**A species has one assigned role, one displayed level and one owned count.** Moving Slugger changes where its entire stack works. Ordinary fusion increases the level and reduces that count by four. The paid +1 level in the recording increases the level while preserving the count. A pet model in our pen represents the assigned species once, regardless of how many duplicate cards the player owns.

## Follow the assignments

| Elapsed time | Observed result | Rule the pen needs |
| --- | --- | --- |
| 00:00–00:14 | Level 46, 364K Power, 1.77K maximum HP. Sparky is initially equipped. The detail preview changes as different cards are inspected. The binder shows Slugger ×6 and Kicker ×7, both at Level 1. | Keep the selected preview, equipped species, copies owned and evolution level as distinct values. |
| 00:16–00:25 | Slugger begins farming on Holder 1. In Holder 3's picker, the same ×6 row reads “On holder 1.” Selecting it moves the model. When viewed from Holder 5, that ×6 row reads “On holder 3.” Puncher ×3 goes to Holder 5. The two models each advertise +$5/s. | A second assignment relocates the existing resident. Six copies still produce one $5/s Slugger. Keep its count intact. [Assignment frames](evidence/species-placement.jpg) |
| 00:34–00:40 | With both earners deployed, the binder shows **Equipped 1/1 · Base +$10/s**. Equipping Slugger produces a toast saying it was taken off the base to fight. The binder reads **1/1 · +$5/s**. | Remove the species from the pen before equipping it. No automatic replacement fills its vacant earning position. |
| 00:46–00:56 | In Holder 3, Slugger ×6 is marked **Equipped** and can be selected. After the farming confirmation, the binder reads **0/1 · +$10/s**. | The reverse transfer works as well. A player can intentionally send the primary to the pen, leaving the fighting slot empty. |
| 02:24–02:28 | With Kicker equipped and the evolved Slugger earning, base income is +$15/s. Equipping the Level 3 Slugger drops income to +$5/s and changes the hotbar. | Settle at the exact old rate before moving the species. Charge the opportunity cost of its current level. |
| 02:46–03:02 | The picker shows Slugger **Level 3 ×2, $10/s, Equipped**. Selecting it produces one +$10/s resident alongside the +$5/s Puncher. The binder shows **0/1 · +$15/s**. Equipping Slugger again gives **1/1 · +$5/s**. | The same exclusivity applies after evolution and with two remaining copies. Preserve its level, count and player Power throughout. |

The player has a real empty combat slot at home. The clip does not show a damaging hit against an enemy while empty. For *Steal a Superhero Pet*, the working adaptation applies the owner's 25% solo damage reduction to a voluntary empty slot using the last granted kit. Only the avatar casts in this state. Returning to the pen, taking a hit or briefly losing sight of the follower model cannot accidentally activate the penalty. [Combat rules](build/02-world-combat-and-content.md)

## What Fuse changes

| Action | Before | After | Effect on the base |
| --- | --- | --- | --- |
| Slugger, ordinary Fuse, 00:58–00:59 | Level 1 ×6, $5/s, lightning ×1, button 5/5 | Level 2 ×2, $8/s, ×1.25, button 2/5 | Remains assigned. With Puncher, +$10/s becomes +$13/s. |
| Kicker, ordinary Fuse, 01:08–01:09 | Level 1 ×7, $6/s, ×1, button 5/5 | Level 2 ×3, $9/s, ×1.25, button 3/5 | Kicker was unassigned. Income remains +$13/s. Kicker is then equipped. |
| Slugger, paid +1 LV, 01:36–01:44 | Level 2 ×2, $8/s, ×1.25 | Level 3 ×2, $10/s, ×1.5 | The native Common–Rare product costs 29 Robux. The base rises from +$13/s to +$15/s while Kicker remains equipped. |
| Slugger, insufficient copies, 01:48 | Level 3 ×2, button 2/5 | The game reports that five copies are required | Level, count and production persist. |

The action requires **five total copies**. Six become two, and seven become three, with one inventory row at the new level. The counter on the button caps at 5/5 even when the owned count is larger. Both free examples in C are individual Fuse actions. The Merge All button becomes unavailable after both stacks fall below five. The paid path demonstrates that a level can advance without consuming any duplicates. [Before and after frames](evidence/evolve-copy-counts.jpg)

### Bulk evolution and new draws on the fresh account

| Fresh time | Before and action | After |
| --- | --- | --- |
| 16:27–16:29 | Mecha is equipped. Brawler is selected for preview at 3/5. Press Merge All. | **“Merged 1 card!”** appears, the button goes gray, Brawler stays 3/5 and displayed base income rises from +$915/s to +$921/s. An eligible species elsewhere in the collection can evolve while the player inspects an ineligible one. |
| 28:42–28:53 | Magnetron has Level 1 ×6, $240/s and ×3. Press Merge All once. | Toast **“Merged 4 cards!”**. Magnetron now shows Level 2 ×2 with $360/s and ×3.75. Sun King remains equipped at Level 1 ×2. The toast reports the batch total. Only part of the grid is visible. |
| 29:45–29:53 | The Level 2 Magnetron stack has two copies. One Elite wrapper reveals two more Magnetrons. | **Both reveal faces already show Level 2, $360/s and ×3.75.** The grid and fuse meter become **Level 2 ×4, Fuse 4/5**. A later duplicate increments the same promoted stack. Duplicate draws within one pack both count. |
| 40:53–40:55 | In a later batch, Mecha starts at Level 1 ×5. Press Merge All. | Mecha shows Level 2 ×1. Earthshaker is also visible at Level 2 ×2 afterward. Sun King retains the equipped check. The base total changes from +$103K/s to +$109K/s. |

For pets, store the species’ evolution level, owned count and assignment together. On a pack draw, increment the count and render the card at the current evolution level. On an ordinary promotion, increment the level and reduce the count by four. Refresh the income of a placed species and the move bar of an equipped one. These examples establish bulk use across an inventory. They leave open whether a single press repeatedly promotes *one* very large stack through multiple levels. [Recorded bulk results and duplicate reveals](17c-fresh-late.md) [Single-result merge and base income](17b-fresh-middle.md)

For the two Common species tested, cash matches rounding the base rate times **1 + 0.5 × evolution rank** to the nearest whole unit, halves up. The shown lightning value matches the rank-zero value times **1 + 0.25 × rank**. Rank zero is displayed Level 1. Fresh adds a Legendary check: Magnetron's first promotion changes $240/s to $360/s and ×3 to ×3.75. The observed values support the fit through Slugger Level 3 and Kicker/Magnetron Level 2. Later levels and the lightning value's exact contribution to damage remain unmeasured. [Progression rules](build/01-progression-and-collection.md)

## The move bar after evolving

Kicker at Level 2 has three usable slots. At 01:16–01:18 the fourth-slot message calls for **one more merge** to unlock **Axe Kick** and the fifth calls for **three more** to unlock **Flying Kick**. The counters express remaining progress. They point to displayed Levels 3 and 5.

At 02:28–02:40 Slugger at Level 3 shows **M1 / E / F / R** plus a fifth locked slot. Hovering F identifies **Fastball**, and hovering R identifies **Bases Loaded**. The R slot also enters cooldown in the later sequence. The fifth slot reads **MERGE 2** and names **Home Plate Slide**. This directly confirms a usable fourth move at Level 3, including when reached through a paid level. Level 5 is advertised by the countdown. The fifth slot's key, actual move behavior and the final evolution cap require a later-rank view. Player Power remains 364K and the Level 46 meter remains at 5.51K / 53.9K in the inspected before-and-after HUDs. [Move labels and requirements](evidence/evolved-move-slots.jpg)

## Additional card and store evidence

The detail browser also supplies six more Level 1 reference entries. All numbers below are displayed values in this session.

| Species | Rarity | Ability / Special | Cash/s | Lightning |
| --- | --- | --- | ---: | ---: |
| Splash | Uncommon | Water Blast / Tidal Wave | $14 | ×1.25 |
| Hothead | Uncommon | Fire Punch / Inferno Uppercut | $15 | ×1.25 |
| Guardian | Rare | Shield Bash / Force Field | $35 | ×1.5 |
| Cyclone | Rare | Air Slash / Tornado | $37 | ×1.5 |
| Earthshaker | Epic | Rock Fist / Earthquake | $98 | ×2 |
| Titan | Epic | Ground Stomp / Giant Form | $100 | ×2 |

The Common–Rare +1 LV native purchase is 29 Robux. Earthshaker and Titan show 49 Robux on their +1 LV buttons. The clip completes the Slugger purchase. The completed Epic flow is unobserved. The publisher lists ten paid level products across its rarity bands, including a separate Sovereign/Admin bracket. The commerce chapter records their advertised prices. [Commerce reference](05-monetization.md)

The separate **Passes** screen lists 2x Luck at 49, 2x Damage at 189, 2x Boss Loot at 199, Galaxy Lord at 799 and Valkyrie at 649 Robux. Its Luck title is truncated on screen. The [monetization chapter](05-monetization.md) reconciles the screenshot with the creator's pass descriptions. These passes and the repeatable card level product have different purchase and ownership behavior.

## Next recording for the remaining combat question

For the reference's fifth move, show an already Level 5 card if available. Equip it, display or hover the fifth slot to expose its name and key, use it once against an ordinary enemy, and reopen its details to show the level and next available upgrade. This can be recorded during normal play. The fresh run settles ordinary bulk fusion and post-evolution duplicate draws.
