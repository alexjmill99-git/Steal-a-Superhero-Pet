# World 1 pet drops and pack balance

**Build 33 ordinary pets for the ten-boss campaign. A complete 77-discovery Index also needs 44 Exclusive pets.** The three free starter choices count inside the 33. The existing atlas supplies all 77 designs. This revision moves 25 previously ordinary designs to five themed Exclusive packs and keeps every permanent ID. A species needs one combat kit, rig, card and ownership record however many packs contain it.

**Implementation count today.** Springback, Echowing and Prismhorn are registered playable starters. Of the 30 further ordinary pets needed, 20 belong to the starting Apprentice pool (S04–S23) and 10 first appear in later packs. S04–S13 already have neutral-pose models and faces staged for review. Their animation, registration and combat passes are still open. A fully playable 77-entry Index would need 74 further species integrations in total, including the 44 Exclusives. [Starter definitions](../../src/shared/Pets/Starters.luau) · [S04–S13 model status](../../world/art/NextTen/README.md)

**Reference count.** In *GameReferenceFresh*, the Index header reads 3/77 at 02:45. The ordinary row counters and locked silhouettes at 02:45–02:56.8 give **4 + 4 + 4 + 4 + 4 + 3 + 3 + 3 + 2 + 2 = 33**. At 02:57.2 a separate header reads **Exclusive 0/44 · Robux & limited packs**. At 33:26 the Worlds screen shows the ten World 1 bosses. These are global discovery rows viewed in World 1. The production decision is to make all 33 ordinary species reachable from its bosses. [Index frames](../evidence/world-one-index-rows.jpg) · [Exclusive silhouettes](../evidence/world-one-exclusive-slots.jpg) · [Boss Index and route](../17c-fresh-late.md)

**Reading the odds.** A guardian chest reserves one sealed wrapper for an eligible player with space. Bank it and open it to draw pets. Every percentage below uses base luck. Draws within a wrapper are independent and allow duplicates. The boss tier percentages match the existing encounter configuration. Pet pools and tuning beyond the measured panels are proposals for the build. [Exact weights by species ID](pet-atlas/world-one-balance.json) · [Encounter rewards](../../src/server/managers/EncounterRewards.luau)

## What each boss can drop

“Possible here” counts distinct ordinary pets across this one boss’s eligible wrappers. “Reachable so far” takes the union across this and all earlier bosses. A new source means a positive chance, however small. It can take many clears to discover a rare pet. The first Yard Custodian clear guarantees Apprentice. The table gives repeat-clear weights.

| Zone and guardian | Sealed wrapper chance | Possible here | First available here | Reachable so far |
| --- | --- | ---: | --- | ---: |
| 1. Calibration Yard · **Yard Custodian** | Apprentice 90%, Relay 10% | 23 | 23 pets, Common through Mythic | 23 |
| 2. Relay Grove · **Relay Marshal** | Relay 70%, Field 30% | 24 | Sunorbit | 24 |
| 3. Sunwell Basin · **Sunwell Regent** | Field 70%, Warden 25%, Horizon 5% | 26 | Stormnet, Faultline | 26 |
| 4. Rime Array · **Rime Astronomer** | Warden 50%, Horizon 30%, Meridian 15%, Zenith 5% | 24 | Hollowbell, Inkwake | 28 |
| 5. Cinder Works · **Furnace Warden** | Warden 20%, Horizon 40%, Meridian 30%, Zenith 10% | 24 | Same species, improved odds on later wrappers | 28 |
| 6. Reclamation Yard · **Purge Overseer** | Horizon 40%, Meridian 35%, Zenith 20%, Nightwatch 5% | 22 | Whiteout, Moontide | 30 |
| 7. Conductor Terrace · **Gilded Conductor** | Meridian 45%, Zenith 35%, Nightwatch 15%, Orbit 5% | 24 | Cometrail, Atlasback | 32 |
| 8. Bulwark Span · **Buttress Colossus** | Meridian 25%, Zenith 40%, Nightwatch 25%, Orbit 10% | 24 | Same species, improved odds on later wrappers | 32 |
| 9. Meridian Reach · **Meridian Seer** | Zenith 40%, Nightwatch 35%, Orbit 20%, Crown 5% | 21 | Galecrown | 33 |
| 10. Seal Spire · **Spire Sealkeeper** | Zenith 25%, Nightwatch 40%, Orbit 25%, Crown 10% | 21 | Same species, improved odds on later wrappers | 33 |

The final court is the best repeat source for Galecrown. Meridian Seer gives a 5% chance of Crown, and Spire Sealkeeper gives 10%. Crown contains Galecrown at 1.5% per draw. Three draws give **4.4328% per Crown**, **0.2216% per Seer wrapper** and **0.4433% per Sealkeeper wrapper**. At that last rate, a player opens about 226 eligible, banked boss wrappers on average before seeing a first Galecrown. This is the baseline cost of the final chase before luck.

## Ordinary pack sizes

The first six single-wrapper yields are recorded. Three draws for each of the last four is provisional. The number of different pets inside a later wrapper can shrink as it focuses on higher rarities. [Single-pack and batch openings](../08-collection-and-economy.md)

| Dispatch | Reference wrapper | Draws | Distinct pets in pool | Highest available rarity |
| --- | --- | ---: | ---: | --- |
| Apprentice | Rookie | 3 | 23 | Mythic · Cragfist, Clocktide, Cloudseed |
| Relay | Hero | 3 | 23 | Mythic · Cragfist, Clocktide, Cloudseed |
| Field | Fighter | 3 | 24 | God · Sunorbit |
| Warden | Champion | 3 | 21 | God · Sunorbit, Stormnet |
| Horizon | Legend | 4 | 18 | God · Sunorbit, Stormnet, Faultline |
| Meridian | Elite | 4 | 19 | Secret · Hollowbell |
| Zenith | Godly | 3 (proposed) | 16 | Secret · Hollowbell, Inkwake |
| Nightwatch | Secret | 3 (proposed) | 14 | Cosmic · Moontide |
| Orbit | Cosmic | 3 (proposed) | 16 | Ancient · Atlasback |
| Crown | Supreme | 3 (proposed) | 13 | Ancient · Atlasback, Galecrown |

## Chance of a named ordinary pet per draw

Read across for a single pet. In a row with four pets, **each** pet has the printed chance. A dash is zero. Column headings are the Dispatch names. Percentages are rounded to four decimal places. The JSON integer weights determine the exact roll.

| Each named pet | Apprentice | Relay | Field | Warden | Horizon | Meridian | Zenith | Nightwatch | Orbit | Crown |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Springback, Echowing, Prismhorn, Zipjack | 17.5035% | 11% | 7.5% | — | — | — | — | — | — | — |
| Mistcloak, Fennecho, Switchstep, Rivetclaw | 5.5011% | 7.75% | 8.25% | 7.5% | — | — | — | — | — | — |
| Frostveil, Voltquill, Fogglass, Tideshell | 1.6203% | 4.5% | 6% | 9% | 7% | 4.25% | — | — | — | — |
| Haildrum, Skyrush, Coilcrest, Verdigris | 0.3001% | 1.4% | 2.5% | 6% | 9% | 7.5% | 3.5% | — | — | — |
| Breakwater, Glassbolt, Snowlens, Rainlope | 0.07% | 0.3% | 0.6375% | 2% | 6.25% | 8.5% | 12.75% | 8.75% | 4.75% | — |
| Cragfist, Clocktide, Cloudseed | 0.0067% | 0.0667% | 0.1333% | 0.6% | 3.3333% | 5.3333% | 7.7% | 12.5% | 12.5% | 4% |
| Sunorbit | — | — | 0.05% | 0.1% | 0.3333% | 0.9% | 3% | 6.6667% | 9.3333% | 13.3333% |
| Stormnet | — | — | — | 0.1% | 0.3333% | 0.9% | 3% | 6.6667% | 9.3333% | 13.3333% |
| Faultline | — | — | — | — | 0.3333% | 0.9% | 3% | 6.6667% | 9.3333% | 13.3333% |
| Hollowbell | — | — | — | — | — | 0.3% | 1.45% | 2.1667% | 4% | 11% |
| Inkwake | — | — | — | — | — | — | 1.45% | 2.1667% | 4% | 11% |
| Whiteout | — | — | — | — | — | — | — | 2.1667% | 4% | 11% |
| Moontide | — | — | — | — | — | — | — | 1% | 1.5% | 6% |
| Cometrail | — | — | — | — | — | — | — | — | 1.5% | 6% |
| Atlasback | — | — | — | — | — | — | — | — | 0.5% | 1.5% |
| Galecrown | — | — | — | — | — | — | — | — | — | 1.5% |

Apprentice fits the 23 entries on the pre-boost Rookie panel at Fresh 02:11–02:18. The six printed per-pet percentages are 17.5%, 5.5%, 1.62%, 0.3%, 0.07% and 0.0067%. Taken literally they sum to 99.9801%. The exact design uses per-pet integer weights of **175,000 / 55,000 / 16,200 / 3,000 / 700 / 67** over **999,801**. This reproduces the printed odds at their original precision. [Rookie panel transcription](../17a-fresh-opening.md)

Relay, Field and Warden give an individual Uncommon 7.75%, 8.25% and 7.5%. These round to about 1 in 13, 1 in 12 and 1 in 13, as the locked card shows at Fresh 02:52.5. At 28:38 Shade lists Cosmic and Secret at 1 in 8 and Godly at 1 in 13. Orbit, Nightwatch and Zenith therefore give each ordinary Mythic 12.5%, 12.5% and 7.7%. Horizon can draw a God and Meridian a Rare, both seen in single-wrapper openings. The other probabilities and subset boundaries are authored. [Observed Horizon and Meridian results](../17c-fresh-late.md)

## Ordinary pet stats and farming targets

These are unboosted **Lv1** values. Pen income is for one assigned earner. The coefficient is the printed lightning stat and a provisional combat tuning input. “Best” ranks one repeat boss wrapper by its chance to contain at least one copy of this particular pet. Travel and fight time can change the fastest farm.

| ID | Pet | Rarity | Pen $/s | Coefficient | Source bosses by zone | Best repeat boss · chance |
| --- | --- | --- | ---: | ---: | --- | --- |
| S01 | Springback | Common | 5 | ×1 | 1–3 | Yard Custodian · 42.42% |
| S02 | Echowing | Common | 5 | ×1 | 1–3 | Yard Custodian · 42.42% |
| S03 | Prismhorn | Common | 6 | ×1 | 1–3 | Yard Custodian · 42.42% |
| S04 | Zipjack | Common | 6 | ×1 | 1–3 | Yard Custodian · 42.42% |
| S05 | Mistcloak | Uncommon | 14 | ×1.25 | 1–5 | Relay Marshal · 21.876% |
| S06 | Fennecho | Uncommon | 15 | ×1.25 | 1–5 | Relay Marshal · 21.876% |
| S07 | Switchstep | Uncommon | 14 | ×1.25 | 1–5 | Relay Marshal · 21.876% |
| S08 | Rivetclaw | Uncommon | 17 | ×1.3 | 1–5 | Relay Marshal · 21.876% |
| S09 | Frostveil | Rare | 38 | ×1.5 | 1–8 | Rime Astronomer · 22.272% |
| S10 | Voltquill | Rare | 40 | ×1.5 | 1–8 | Rime Astronomer · 22.272% |
| S11 | Fogglass | Rare | 37 | ×1.5 | 1–8 | Rime Astronomer · 22.272% |
| S12 | Tideshell | Rare | 35 | ×1.5 | 1–8 | Rime Astronomer · 22.272% |
| S13 | Haildrum | Epic | 98 | ×2 | 1–10 | Furnace Warden · 25.009% |
| S14 | Skyrush | Epic | 100 | ×2 | 1–10 | Furnace Warden · 25.009% |
| S15 | Coilcrest | Epic | 95 | ×2 | 1–10 | Furnace Warden · 25.009% |
| S16 | Verdigris | Epic | 92 | ×2 | 1–10 | Furnace Warden · 25.009% |
| S17 | Breakwater | Legendary | 240 | ×3 | 1–10 | Gilded Conductor · 29.493% |
| S18 | Glassbolt | Legendary | 250 | ×3 | 1–10 | Gilded Conductor · 29.493% |
| S19 | Snowlens | Legendary | 260 | ×3 | 1–10 | Gilded Conductor · 29.493% |
| S20 | Rainlope | Legendary | 270 | ×3 | 1–10 | Gilded Conductor · 29.493% |
| S21 | Cragfist | Mythic | 750 | ×5 | 1–10 | Spire Sealkeeper · 27.949% |
| S22 | Clocktide | Mythic | 780 | ×5 | 1–10 | Spire Sealkeeper · 27.949% |
| S23 | Cloudseed | Mythic | 820 | ×5 | 1–10 | Spire Sealkeeper · 27.949% |
| S47 | Sunorbit | God | 2,000 | ×8 | 2–10 | Spire Sealkeeper · 19.519% |
| S25 | Stormnet | God | 2,200 | ×8.25 | 3–10 | Spire Sealkeeper · 19.519% |
| S32 | Faultline | God | 2,400 | ×8.5 | 3–10 | Spire Sealkeeper · 19.519% |
| S27 | Hollowbell | Secret | 6,000 | ×12 | 4–10 | Spire Sealkeeper · 9.448% |
| S28 | Inkwake | Secret | 7,200 | ×13 | 4–10 | Spire Sealkeeper · 9.448% |
| S29 | Whiteout | Secret | 8,500 | ×14 | 6–10 | Spire Sealkeeper · 8.376% |
| S41 | Moontide | Cosmic | 24,000 | ×24 | 6–10 | Spire Sealkeeper · 3.99% |
| S48 | Cometrail | Cosmic | 28,500 | ×26 | 7–10 | Spire Sealkeeper · 2.802% |
| S37 | Atlasback | Ancient | 70,000 | ×40 | 7–10 | Spire Sealkeeper · 0.816% |
| S58 | Galecrown | Ancient | 90,000 | ×46 | 9–10 | Spire Sealkeeper · 0.443% |

The three starter choices are Springback, Echowing and Prismhorn. Grant the selected pet once. Apprentice can draw all three plus Zipjack. The early pen values retain the filmed $109/s → $71/s fixture when Frostveil comes out of the pen. Breakwater uses the $240/s ×3 Legendary anchor, Cragfist uses Shade’s $750/s ×5, Cloudseed uses Reaper’s $820/s ×5, and Sunorbit uses Sun King’s $2,000/s ×8. Other values are tuning, including the two Ancient earners. At displayed level `L`, pen yield per assigned species is `floor(base × (1 + 0.5 × (L − 1)) + 0.5)`. Displayed coefficient is `base × (1 + 0.25 × (L − 1))`. [Evolution readings](../15-duplicate-placement-and-evolution.md) · [Late-run card values](../17c-fresh-late.md)

## The 44 Exclusive entries

These slots match the card labels counted down the four-column Exclusive grid at Fresh 02:57–03:01. **Epic 1, Legendary 4, Mythic 4, God 4, Secret 4, Cosmic 2, Ancient 1, Exotic 2, Limited 7, Sovereign 3, Developer 3, Creator 2, Clan 4, Apex 1, Admin 2.** Exclusive is an Index section. The rarity below is printed on the pet. [Silhouette count](../evidence/world-one-exclusive-slots.jpg)

**Boss source for every entry in this section is none (0% across all ten ordinary chests).** The nine named wrappers each draw one pet. The first four use the one-card odds shown in Recording A at 01:29–01:45. Sunfoil Guild also has a Day 4 source and Polar Soundings a Day 7 source in the existing daily design. The five new sets use the existing limited-shop rotation with one proposed 40/30/18/9/3 split each. Vortexlynx is a guaranteed direct grant on its featured offer. These 44 slots fill the full Index and do not gate the ten ordinary row claims. [Filmed limited wrappers and daily offers](../05-monetization.md)

| Wrapper or direct source | ID | Pet | Printed rarity | Chance per wrapper or grant | Pen $/s | Coefficient |
| --- | --- | --- | --- | ---: | ---: | ---: |
| Three Tempests | L01 | Stormray | Sovereign | 50% | 260,000 | ×117 |
| Three Tempests | L02 | Squallfin | Sovereign | 33% | 264,000 | ×119 |
| Three Tempests | L03 | Stillwind | Sovereign | 17% | 268,000 | ×121 |
| Bell Tower Court | L04 | Ashbell | Legendary | 50% | 300 | ×3.3 |
| Bell Tower Court | L05 | Duskbell | Mythic | 25% | 950 | ×5.5 |
| Bell Tower Court | L06 | Belltusk | God | 15% | 2,700 | ×9.2 |
| Bell Tower Court | L07 | Reapjack | Secret | 7% | 7,700 | ×13 |
| Bell Tower Court | L08 | Dawnchime | Ancient | 3% | 90,000 | ×46 |
| Polar Soundings | L09 | Floecrest | Legendary | 50% | 270 | ×3.1 |
| Polar Soundings | L10 | Sleetcoat | Mythic | 25% | 850 | ×5.1 |
| Polar Soundings | L11 | Icewire | God | 15% | 2,400 | ×8.4 |
| Polar Soundings | L12 | Berguga | Secret | 7% | 6,800 | ×12 |
| Polar Soundings | L13 | Winterglass | Cosmic | 3% | 70,000 | ×40 |
| Sunfoil Guild | L14 | Foilroll | Epic | 50% | 120 | ×2.2 |
| Sunfoil Guild | L15 | Sunstreak | Legendary | 25% | 380 | ×3.6 |
| Sunfoil Guild | L16 | Foilwing | Mythic | 15% | 950 | ×5.5 |
| Sunfoil Guild | L17 | Sunbastion | God | 5% | 2,600 | ×8.5 |
| Sunfoil Guild | L18 | Goldchirr | Secret | 5% | 7,500 | ×12 |
| Weatherfront | S26 | Zephyroo | Mythic | 40% | 780 | ×5 |
| Weatherfront | S36 | Sirocco | God | 30% | 2,100 | ×8 |
| Weatherfront | S30 | Downburst | Secret | 18% | 7,200 | ×13 |
| Weatherfront | S31 | Blueflash | Cosmic | 9% | 28,000 | ×32 |
| Weatherfront | S54 | Typhoon | Exotic | 3% | 96,000 | ×52 |
| Tideglass | S24 | Floeglide | Legendary | 40% | 260 | ×3 |
| Tideglass | S35 | Snowdial | Limited | 30% | 3,100 | ×9.5 |
| Tideglass | S46 | Prismotl | Limited | 18% | 7,000 | ×13 |
| Tideglass | S53 | Glassrain | Limited | 9% | 18,000 | ×21 |
| Tideglass | S49 | Highwater | Limited | 3% | 52,000 | ×36 |
| Canopy Signal | S39 | Reedveil | Clan | 40% | 2,400 | ×8.5 |
| Canopy Signal | S40 | Vanetail | Clan | 30% | 3,800 | ×10 |
| Canopy Signal | S34 | Beacorn | Clan | 18% | 5,800 | ×12 |
| Canopy Signal | S38 | Chimecrest | Clan | 9% | 9,200 | ×15 |
| Canopy Signal | S50 | Sevenbell | Limited | 3% | 23,000 | ×26 |
| Night Sky | S42 | Meridart | Developer | 40% | 3,300 | ×9.5 |
| Night Sky | S45 | Starlace | Developer | 30% | 5,500 | ×12 |
| Night Sky | S43 | Eclipsa | Developer | 18% | 8,000 | ×14 |
| Night Sky | S44 | Zenith | Creator | 9% | 14,000 | ×19 |
| Night Sky | S56 | Longnight | Creator | 3% | 30,000 | ×28 |
| Crown Vault | S33 | Cairnshell | Limited | 40% | 9,500 | ×15 |
| Crown Vault | S52 | Orbithorn | Limited | 30% | 16,000 | ×20 |
| Crown Vault | S55 | Lodestar | Apex | 18% | 42,000 | ×34 |
| Crown Vault | S57 | Sunwheel | Admin | 9% | 82,000 | ×48 |
| Crown Vault | S51 | Crownfang | Admin | 3% | 110,000 | ×58 |
| Featured direct grant | F01 | Vortexlynx | Exotic | 100% | 130,000 | ×70 |

## Modifiers and other sources

- The proposed Mystery reward grants one sealed ordinary wrapper. Its wrapper chances are Apprentice 30%, Relay 30%, Field 25%, Warden 10%, Horizon 5%. Open the awarded wrapper using its own pool and draw count.
- For a pet with per-draw chance `p` in an `n`-draw wrapper, the chance per wrapper is `1 − (1 − p)^n`. For a boss with multiple wrapper tiers, multiply each tier’s per-wrapper result by that tier’s chest probability and sum. The starter guarantee, Mystery roll and featured direct grant each resolve at their own step.
- A standard wrapper stars all eligible pets in its highest rarity. Three Tempests stars Stillwind. Other exclusive wrappers star their final two entries above. The greatest applicable luck factor is ×1, ×1.5 or ×2. If the starred group has base mass `q`, give its members `m × p` and every other member `p × (1 − m × q)/(1 − q)`. Luck adjusts the pet roll. Boss tier weights and guaranteed grants are fixed in this design.
- Claim bonuses for the ten ordinary rows are +5%, +5%, +10%, +10%, +15%, +20%, +25%, +30%, +40%, +50% Cash and Power, in rarity order. The first five also award Relay, Field, Warden, Meridian and Horizon respectively. Upper-row percentages are visible in the Index scroll. [Recorded claims](../17b-fresh-middle.md) · [Upper-row headers](../evidence/world-one-index-rows.jpg)

## Reference measurements still open

The recording establishes the 33/44 split, the Rookie pool, several named-card sources and six ordinary draw counts. Exact pool sizes and rates for the other nine standard wrappers, as well as the full original per-zone drop tables, remain open. To measure them, start in World 1 with Luck inactive, open each Hero-through-Supreme pack’s **?** panel, and scroll from the first entry to the last with overlapping rows. For Godly through Supreme, show one wrapper in inventory, open exactly one and hold on its full receipt. At bosses 7–10, show the boss name, carry and bank counts before the kill, the chest result, then the bank increment. A chest odds panel, if available, can establish the tier weights. Individual recorded clears can establish eligible wrappers. [Recording request](../parity/open-questions.md)
