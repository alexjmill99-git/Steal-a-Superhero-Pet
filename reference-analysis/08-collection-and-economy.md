# Packs, loadouts, card holders and the economy

At 03:16 one Rookie Pack yields **three owned copies across two new card types**. At 08:21 the Index reads **7/77** even though the inventory owns more than seven copies. At 08:14 one of those discoveries changes from a $38/s producer into the player’s fighting card. The game needs distinct records for a pack, a discovered type, a stack of copies, a combat selection and a base assignment.

Unprefixed timestamps below refer to the original recording, A. **Fresh** timestamps refer to [GameReferenceFresh.mp4](../GameReferenceFresh.mp4). The fresh run follows the same systems through a full carrier, higher-tier packs, two-copy draws on an evolved species and seven normal rebirths.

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

**Fresh single-wrapper yields.** These openings link a wrapper consumed to the number of cards revealed. The same species can appear more than once, including twice at its current evolved level.

| Wrapper | Draws in a single observed opening | One recorded result |
| --- | ---: | --- |
| Rookie | 3 | Slugger, Slugger, Brawler (A 03:14–03:17). The full unboosted Rookie odds panel is transcribed at Fresh 02:11–02:18. [Opening and chances](17a-fresh-opening.md) |
| Hero | 3 | Brawler, Splash, Frostbite (Fresh 22:05). |
| Fighter | 3 | Kicker, Guardian, Magnetron (Fresh 22:15). |
| Champion | 3 | Sparky, Lazer, Mecha (Fresh 22:24). |
| Legend | 4 | Frostbite twice, Chrono, Sun King (Fresh 23:10–23:19). [Single-pack prompt and result](evidence/fresh-mid-collection.jpg) |
| Elite | 4 | Guardian, Lazer, Magnetron, Mecha (Fresh 27:53). The claimed Elite reward later gives two evolved Magnetrons (29:45–29:53). [Late-run pack and evolution evidence](17c-fresh-late.md) |

Tie the authored reward count to each wrapper. Batch-opening multiple wrappers combines their reveals. The sample establishes the six listed standard wrappers and leaves the yield of later tiers open. Index rows can themselves award a wrapper, creating another chance at a discovery without entering combat.

**Card Shrine.** Its locked screen names Dominus Infernus at Fresh 06:47–07:12. The fifth boss's defeat at 25:46 explicitly unlocks it. The recording establishes the prerequisite. A post-unlock visit showing its available actions, input and resulting reward would settle how to implement the shrine itself. [Fifth-boss unlock](evidence/fresh-mid-gates-and-cargo.jpg)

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

Fresh 02:45–03:01 scrolls the entire Index. The ten ordinary rarity rows hold 4 Common, 4 Uncommon, 4 Rare, 4 Epic, 4 Legendary, 3 Mythic, 3 God, 3 Secret, 2 Cosmic and 2 Ancient cards. The next header reads **Exclusive 0/44 · Robux & limited packs**. That accounts for all 77 entries. Multiple boss wrappers can point to the same ordinary species. [Upper-row counters](evidence/world-one-index-rows.jpg) · [Exclusive grid](evidence/world-one-exclusive-slots.jpg)

### Completed Index rows on the fresh account

| Row | Fresh claim | What changes |
| --- | --- | --- |
| Common, 4/4 | 09:55 | +5% Cash & Power and one Hero Pack. Its three cards include Mecha, which the player uses against later bosses. |
| Rare, 4/4 | 22:52–22:53 | +10 percentage points and one Champion Pack. The aggregate goes from +5% to +15% at 20/77 discovered. |
| Legendary, 4/4 | 22:55–22:56 | +15 percentage points and one Legend Pack. The header now reads +30% at the same discovery count. Uncommon is still 3/4. The additional Legend supplies the God card Sun King at 23:19. |
| Uncommon, 4/4 | 28:35–28:40 | +5 percentage points and one Fighter Pack. The later claim is consistent with the incomplete row seen when Rare and Legendary paid out. |
| Epic, 4/4 | 28:35–28:40 | +10 percentage points and one Elite Pack. The aggregate moves from +35% to +45%. Both fresh reward wrappers are visible at 29:28. |

Discovery, row completion and claiming are separate events. The player can claim a higher rarity while an earlier row is incomplete. The live header, checkmark, confetti and wrapper give immediate feedback. The footage measures the displayed bonuses and granted wrappers; isolating the per-tick multiplier formula would require holding the other modifiers constant. [Index claims and loadout changes](17b-fresh-middle.md) [Later claims and openings](17c-fresh-late.md)

**Evolved duplicates and bulk use.** At Fresh 28:42–28:45, Merge All reports four merges and takes Magnetron from Level 1 ×6 to Level 2 ×2. At 29:45–29:53, the Elite pack gives two more Magnetrons at Level 2 and the grid reads Level 2 ×4. The species keeps its level and rate. [Fusion and duplicate evidence](15-duplicate-placement-and-evolution.md)

## Sources, sinks and purchasing power

| Resource | Visible sources | Visible uses or exposures |
| --- | --- | --- |
| Cash, green bills and $ | Starts at $100; enemy K.O.s, boss chest rewards and base cash/second. Cash bundles and green totals appear during combat. | Bench, stat upgrades, trails, auras and potions. The same wallet that is short for a $250 bench at 02:04 can pay $3K for a trail at 07:45. |
| Power / level progress | Bench repetitions, battle/loot rewards and a free +5K shop step. A completed level increases maximum HP early in the run. | Gates/objectives, rebirth eligibility and combat progression. A larger Power total is insufficient to establish affordability or survival on its own. |
| Pack capacity | Base upgrade menu starts at five. Fresh 30:46–31:02 shows $5K to increase from five to six, $20K quoted next and ten slots at rank 5/10. | At Fresh 21:18–21:56 the player opens more chests while full. Currency and Power still arrive, an overflow warning appears and five wrappers bank. With ten slots, a later 6/10 return credits six packs (39:45), including a repeat win on the same boss. [Capacity and bank frames](evidence/fresh-mid-gates-and-cargo.jpg) |
| Cards, copies and discoveries | Combat/chest packs, daily reward and paid shop offers. | One fighting card, home income, five-copy fusion requirement and Index sets. Card-detail screens express utility before the player has to select a role. |
| Robux | Displayed by the Roblox currency icon, including on buttons with colored backgrounds. | Fixed card, packs, boosts, currency, upgrade shortcuts, luck, skip and recovery offers. See [the shop chapter](05-monetization.md) and [three native product prompts in B](12-second-recording.md). |

### Specific soft-currency controls

| System and time | Starting state / first visible prices | Effect or outcome |
| --- | --- | --- |
| Stats · 01:02–01:07 | Cash Multiplier ×1, level 0/50, $1.5K. Max Health +0%, 0/50, first FREE. Carry Capacity 5, 0/10, $5K. Crit Chance 10%, 0/50, $2K. Ability Cooldown −0%, 0/50, $2.5K. Streak Time 5s, 0/50, $1K. | Free health purchase at 03:50–03:51 visibly grants +10%, changes the next price to $775 and raises HUD max HP from 444 to 488. Other rows are offers here. |
| Bench · A 00:24, 03:47, 07:20; B 00:07–00:13 | $250 for 1 → 2, then $315. B shows $20.2K, $25.4K and $32K paid in succession, then $40.4K quoted for 23 → 24. | The bench stays usable through the upgrades and purchase prompts. A neighbor's sign quotes $256K for 31 → 32. [Second recording](12-second-recording.md) |
| Trails · 04:01–04:03, 07:45–07:46 | Walk speed 30 before White. White free +8; Lime $3K +15; Sky $15K +22; Bubblegum $60K +30; Frost $240K +40. Menu shows 14 total. | White yields 38. Buying and equipping Lime yields 45 with 2/14 owned. The two bonuses replace one another in these displayed totals. |
| Auras · 04:09–04:11, 07:56–07:59 | 14 total. Glow free ×1.5 Power & HP, Windy $9K ×2, Cold $45K ×3, Emerald $180K ×4, Lightning $820K ×5. | A's attempt at Windy opens a cash offer. Fresh buys Windy at 10:39, Cold around 12:17, Emerald at 17:29 and Lightning at 24:10. Lightning takes displayed max HP from 14.2K to 17.7K at Level 69. |
| Potions · A 04:23–04:25; Fresh 17:31–17:45, 24:49–24:56 | A shows Luck, Power and Strength (Damage). Fresh visibly stocks **Luck, Power and Health Potion I**. Base slots hold up to three, $10K or 19 Robux each, ×1.5 for 5:00. | Fresh lets the player buy stock into Items, then **Use** each bottle. Two of one kind show ×1.5 with nearly ten minutes left. Using another at 24:53–24:55 adds five minutes to the running timer. The three types coexist and consuming the last items restores the empty state. A matched pair of per-species odds panels would establish what Luck changes in the displayed table. |
| Rebirth · A 01:00–01:01; Fresh 31:18–33:42 | Level 10 first requirement, ×1 → ×1.5 Cash & Power. Fresh shows seven normal rebirths, reaching ×4.5. | The player keeps the wallet, evolved cards, income assignments, trainer tier, expanded capacity and prior boss checks. The first reset shows Level 1, 0 Power and 0/100 XP; the temporary boost timer continues. [Recorded thresholds and retention](17c-fresh-late.md) |

## Tuning questions for the build

The two first-session references now exist. A accepts the free +5K. In Fresh the first playable HUD appears at 00:49, Noob King falls at 01:29.5 and the Rookie wrapper banks at 01:58.5. Use the latter as the initial earned route in the pet prototype. Compare cash per minute, boss time and packs banked when the same strong pet fights or earns at home. A demonstrates a $38/s opportunity cost for Frostbite. Fresh shows that a new card from a free row-completion reward can change the next expedition's kit. [Unboosted first-session progression](17a-fresh-opening.md)
