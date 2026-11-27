# Packs, loadouts, card holders and the economy

At 03:16 one Rookie Pack yields **three owned copies across two new card types**. At 08:21 the Index reads **7/77** even though the inventory owns more than seven copies. At 08:14 one of those discoveries changes from a $38/s producer into the player’s fighting card. The game needs distinct records for a pack, a discovered type, a stack of copies, a combat selection and a base assignment.

## From a chest to an owned card

| State | What the player sees | Transition in the footage |
| --- | --- | --- |
| Boss defeated | Chest in the court, return portal, boss respawn timer | At 02:44 the objective still asks for loot. The 1/5 indicator is already visible by the K.O. The chest opens and the Rookie Pack label appears around 02:46. The server grant instant is unknown. |
| Pack carried | Wrapper beside avatar, count such as 1/5, 2/5 or 3/5 | At 05:59 two wrappers flank the player. Boss gates can be crossed while carrying. Death can forfeit this stack. |
| Pack banked | Abilities → Packs has a count badge by wrapper type | First return exposes Rookie ×1 at 02:56. After the next return, 06:05–06:06 shows Rookie ×1, Hero ×1 and Fighter ×1. The Outlaw chest says +Fighter Pack at 05:56.6 and +Hero Pack on the later trip at 09:11.1. One boss can produce different packs across visits. |
| Pack opening | Quantity dialog, drag-to-rip wrapper, card backs, flip individually or Reveal All, rarity banner, NEW flags, Collect | At 03:14 the first Slugger has NEW and the second Slugger has no NEW marker. This is a useful test case for duplicate and discovery updates within one reveal. |
| Owned inventory | Card art, level and stack count; separate selected-detail panel and equipped check | After first reveal the Cards grid shows Brawler ×1, Puncher ×1 and Slugger ×2. Selecting a card for inspection alone need not change equipment. |
| Assigned role | Equipped check and move icons for combat; upright card, rarity and dollars/second over a physical holder for income | The starter Puncher sits on Holder 1 at 03:42. At 08:14 the game explicitly takes Frostbite off the base to fight. |

### Opening results actually shown

| Approximate reveal | Pack | Cards shown |
| --- | --- | --- |
| 03:14–03:17 | Rookie | Slugger, Slugger, Brawler |
| 06:18–06:21 | Rookie | Kicker, Toxic, Frostbite |
| 06:29–06:32 | Hero | Slugger, Kicker, Sparky |
| 06:40–06:42 | Fighter | Kicker, Toxic, Sparky |

The four openings plus the initial Puncher produce 13 owned copies. The later counts reconcile as Slugger 3, Kicker 3, Toxic 2, Sparky 2, and one each of Brawler, Frostbite and Puncher. This is an audit of this sequence, not a drop-rate estimate. The limited paid packs in the shop explicitly advertise one card per pack. Use the product definition when interpreting quantity.

### Verified card examples at Level 1

The last column reproduces the on-card lightning-icon value. Its relationship to damage, Power gain and ability coefficients would need a controlled test. Sources are 00:51–00:55, 03:14–03:28, 06:20, 06:32, 06:42 and 08:03–08:24.

| Card | Rarity | Ability | Special | Base rate | Lightning icon |
| --- | --- | --- | --- | ---: | ---: |
| Puncher | Common | Power Jab | Mega Punch | $5/s | ×1 |
| Slugger | Common | Bat Swing | Home Run Smash | $5/s | ×1 |
| Brawler | Common | Headbutt | Body Slam | $6/s | ×1 |
| Kicker | Common | Spin Kick | Tornado Kick | $6/s | ×1 |
| Toxic | Uncommon | Acid Spit | Toxic Wave | $14/s | ×1.25 |
| Frostbite | Rare | Ice Shard | Blizzard | $38/s | ×1.5 |
| Sparky | Rare | Zap Punch | Lightning Bolt | $40/s | ×1.5 |

**What “best” did here.** With Slugger fighting, the other six types can account exactly for the base rate: 40 + 38 + 14 + 6 + 6 + 5 = **$109/s**. At 08:14–08:15 Equip Best selects Frostbite, displays a message that it took Frostbite off the base, and reports **$71/s**. The $38/s change matches the card that left. The UI does not automatically fill that gap with the newly unequipped Slugger during this transition. Sparky has a higher cash rate than Frostbite. The footage therefore gives no basis for implementing combat Equip Best as a sort by passive cash rate.

## Making passive income legible

![The first occupied holder and a later row with multiple cards, rarities and cash rates](evidence/08-holders.jpg)

A plot offers numbered circular holders and a separate **Place Best Cards** control beside the shield wall. Entering a holder opens a picker that lists candidate rates and marks assigned cards with their holder number. At 06:56 Sparky earns $40/s on Holder 3. At 07:04 the menu lists Frostbite on 5, Toxic on 7, Brawler on 9 and Kicker on 2. A toast says six best cards placed. A green check in the picker can mean the card is already committed, so the smaller assignment text matters. In the world, a player can walk the lineup and read the earnings without opening inventory. A Take Back interaction is visible on Puncher.

World labels and the inventory footer agree with actual wallet movement. From **07:12 to 07:16**, the rounded balance moves from about **$5.26K to $5.69K** at constant level, an increase of about $430 in four seconds, close to four seconds at $109/s. Between **11:40 and 11:48** cash keeps rising at home after death. The exit screenshot adds an explicit claim that cards keep earning while away: **+$26.8K/hour** and **$644K tomorrow** in the illustrated state. Actual return credit, the original cap and the offline-to-online ratio still require observation. [Exit evidence and settlement design](13-exit-and-offline-income.md)

At 07:04.25, Holder 10 is open after “Best cards placed: 6.” Kicker ×3 appears on one holder and Sparky ×2 on another. At 07:08–07:09 the automatic button says the best selections are already on the holders. The later manual test resolves what happens with duplicates: Slugger ×6 moves between holders, and assigning it while equipped clears the combat slot. [Follow-up assignment evidence](15-duplicate-placement-and-evolution.md) [Automatic placement and duplicate counts](evidence/duplicate-and-placement-rules.jpg)

## Duplicate and collection incentives

- **Fusion.** Each card has a level, copies-owned count and Fuse progress out of five. At 08:19–08:20, Slugger reads 3/5 and the game reports that five copies are needed and there is nothing to merge. The detail panel also offers +1 LV at 29 Robux. The follow-up demonstrates Slugger Level 1 ×6 → Level 2 ×2 and Kicker Level 1 ×7 → Level 2 ×3. Slugger's paid +1 then produces Level 3 ×2, preserving both copies and its earning assignment. [Follow-up measurements](15-duplicate-placement-and-evolution.md)
- **Discovery.** Index starts at 1/77, rises to 3/77 after the first Rookie Pack and reads 7/77 after the later openings. Four Common entries complete a row and expose Claim. Earlier the same row advertises +5% next to cash/Power symbols. The overall bonus still reads +0% at 08:24.7; completing the row and applying its bonus are separate moments.
- **Finding a missing card.** Undiscovered entries are silhouettes with locks and question marks. A discovered card’s detail lists packs and “1 in N” values. Puncher and Slugger show Rookie 1 in 6, Hero 1 in 9 and Fighter 1 in 13 in their respective detail views. Common, Uncommon, Rare, Epic and Legendary row labels are seen as the index scrolls. These examples do not establish the complete loot table.

## Sources, sinks and purchasing power

| Resource | Visible sources | Visible uses or exposures |
| --- | --- | --- |
| Cash, green bills and $ | Starts at $100; enemy K.O.s, boss chest rewards and base cash/second. Cash bundles and green totals appear during combat. | Bench, stat upgrades, trails, auras and potions. The same wallet that is short for a $250 bench at 02:04 can pay $3K for a trail at 07:45. |
| Power / level progress | Bench repetitions, battle/loot rewards and a free +5K shop step. A completed level increases maximum HP early in the run. | Gates/objectives, rebirth eligibility and combat progression. A larger Power total is insufficient to establish affordability or survival on its own. |
| Pack capacity | Base upgrade menu shows five packs before upgrades. Wrapper count travels with the avatar. | Limits an expedition’s carried loot. Three are lost below capacity on death. Behavior when trying to take a sixth pack is unverified. |
| Cards, copies and discoveries | Combat/chest packs, daily reward and paid shop offers. | One fighting card, home income, five-copy fusion requirement and Index sets. Card-detail screens express utility before the player has to select a role. |
| Robux | Displayed by the Roblox currency icon, including on buttons with colored backgrounds. | Fixed card, packs, boosts, currency, upgrade shortcuts, luck, skip and recovery offers. See [the shop chapter](05-monetization.md) and [three native product prompts in B](12-second-recording.md). |

### Specific soft-currency controls

| System and time | Starting state / first visible prices | Effect or outcome |
| --- | --- | --- |
| Stats · 01:02–01:07 | Cash Multiplier ×1, level 0/50, $1.5K. Max Health +0%, 0/50, first FREE. Carry Capacity 5, 0/10, $5K. Crit Chance 10%, 0/50, $2K. Ability Cooldown −0%, 0/50, $2.5K. Streak Time 5s, 0/50, $1K. | Free health purchase at 03:50–03:51 visibly grants +10%, changes the next price to $775 and raises HUD max HP from 444 to 488. Other rows are offers here. |
| Bench · A 00:24, 03:47, 07:20; B 00:07–00:13 | $250 for 1 → 2, then $315. B shows $20.2K, $25.4K and $32K paid in succession, then $40.4K quoted for 23 → 24. | The bench stays usable through the upgrades and purchase prompts. A neighbor's sign quotes $256K for 31 → 32. [Second recording](12-second-recording.md) |
| Trails · 04:01–04:03, 07:45–07:46 | Walk speed 30 before White. White free +8; Lime $3K +15; Sky $15K +22; Bubblegum $60K +30; Frost $240K +40. Menu shows 14 total. | White yields 38. Buying and equipping Lime yields 45 with 2/14 owned. The two bonuses replace one another in these displayed totals. |
| Auras · 04:09–04:11, 07:56–07:59 | 14 total. Glow free ×1.5 Power & HP, Windy $9K ×2, Cold $45K ×3, Emerald $180K ×4, Lightning $820K ×5. | Glow becomes equipped and max HP rises to 733 at Level 23. The attempt at Windy leads to a cash offer. A successful Windy grant is unobserved. |
| Potions · 04:23–04:25 | Luck, Power and Strength bottles; 3/3 stock each, zero owned, $10K or 19 Robux each. Each promises ×1.5 to its respective stat for 5:00. The Strength bottle names Damage. | The countdown to new stock reads about 24:42; Restock is 29 Robux. Inventory consumption, stacking and expiration remain unknown. |
| Rebirth · 01:00–01:01 | Level 10 first requirement; ×1 → ×1.5 cash and Power. | UI says cash kept, Power reset. Skip Rebirth is a separately priced shortcut. Standard, paid and subsequent rebirths are untested. |

## Tuning questions for the build

Test two clean routes, one taking the +5K claim and one leaving it untouched. Record time to first boss, first $250, first three-card reveal and first $/s. Then run the same zone with the same card on a holder and in combat. Compare cash per minute, boss duration and packs banked per trip. These measures expose whether equipping the stronger card pays for the income forgone. The present run supplies the $38/s opportunity cost; it cannot establish the optimal loadout for the population.
