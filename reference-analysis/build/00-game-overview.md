# Steal a Superhero Pet — the player’s guide to the game design

**Production scope.** World 1 requires ten playable zones and ten bosses. The first four form the interim review slice. Use the [phased implementation manual](production/README.md) and [World 1 content ledger](production/world-one-content-ledger.md) for the complete route, evidence and open captures.

Steal packs from bosses, bring them home and open them to collect superhero pets. Each species gives you a combat kit and can also earn cash in your pen. You decide which species to take into combat and how much unbanked loot to risk. Here is the current build plan. Creature names, map names, prices, reward schedules and balance targets below are working choices or reference prices. The five-pet team cap, independent player and pet casting, player-only targeting, pen and boss-only stealing are project decisions.

## 1. The first session

| Moment | What the player does and unlocks |
| --- | --- |
| Arrive at home | Start at player Level 1 with 100 HP, $100, zero Power, a tier-1 training station, five cargo spaces and an empty ten-resident pen. Choose **one free starter**. The proposed choices are Springback for kinetic strikes, Echowing for sonic sweeps and Prismhorn for hard-light charges and shielding. Preview each power. The other two remain available from regular packs. The designs take Pokémon-style creature identity and starter choice as references. Their combat identities come from superhero abilities. |
| Learn to train | Interact with the station just outside the pen. The working prop is a charge beacon. Each pulse gives shared Power and fills the player-level bar. At Level 2 the tutorial points into the first field. Station tiers increase the gain per pulse. The first upgrade costs $250. |
| Learn to fight | From the first playable plot, the fresh run reaches the Level 10 threshold in about 27 seconds, beats Noob King in about 41 seconds and banks in about 70 seconds. Fight ordinary mobs for cash and Power. Quick successive defeats build a timed reward streak. At **player Level 10**, the first guardian opens and the first optional rebirth becomes available. Training, kills and the free +5K Power offer can each cross the threshold. |
| Make the first theft | Beat the guardian, open your personal chest and take a sealed starter-grade pack. The small home portal safely banks it. Tear the wrapper, reveal the three draws, collect, and equip a pet. Assign a different species to the pen and see its cash rate. If every first-pack draw duplicates the starter, a separate tutorial reward supplies a second species. |
| Prepare to go out again | Upgrade the station, claim the first free health upgrade, equip the free White Trail and Glow Aura, and claim the Day 1 Hero-grade pack. The next expedition is the player's first real opportunity to walk past a safe exit with something to lose. |

## 2. Expeditions, bosses and loss

The current hub has six personal plots. World 1 contains ten connected zones and ten bosses. The table below describes the first four zones in the playable slice. Each has open ground, clusters of ordinary mobs, a landmark and a guardian court. Approaching mobs shows an alert. They chase, telegraph a hit, recover and eventually return to their spawn area if drawn too far. Chains of ordinary kills increase cash and Power payouts.

In the original, Frozen Peaks hosts the fourth of ten World 1 bosses. The fresh run clears the Volcano and Toxic Wasteland afterward, fights the seventh boss in Thunder Peaks and banks six packs. The fourth clear opens the fifth zone. Ten different cleared boss records complete World 1. Fresh shows the late three boss names in the Worlds record; later fields and the final clear still need footage. [Original World 1 evidence](../17c-fresh-late.md)

| Region and guardian | Fight and reward |
| --- | --- |
| Calibration Yard · Yard Custodian | The Ruins equivalent. Learn a straight attack lane and a circular warning. The first tutorial chest guarantees a Rookie-grade pack. |
| Relay Grove · Relay Marshal | The Forest equivalent. A faster sequence mixes lanes, flashes and discs. Repeated clears can yield different packs, including Hero or Fighter. |
| Sunwell Basin · Sunwell Regent | The Desert equivalent. Sand eruptions cover marked ground. Higher-tier chests make continuing with cargo more valuable. |
| Rime Array · Rime Astronomer | The Frozen Peaks equivalent. Large ice lanes, pulses and targeted circles threaten a substantially stronger player. Beating this guardian earns the fourth check and onward access to the Volcano. The return device offers a separate banking decision. |

- **At every court**, the guardian guards the next gate. Eligible contributors earn their own chest and clearance. Taking the small home portal deposits all revealed, carried packs. Walking through the large forward gate keeps them at risk. Bosses respawn, and a guardian can be fought again for another pack. The Worlds menu can track the route.
- **Cargo starts at five.** Sealed packs visibly follow the player with a count such as 3/5. Full capacity limits additional packs, including the bonus from double boss loot. Previously carried packs stay in place.
- **Avatar death** returns the player home at full health. Unbanked cargo follows the loss policy. Personal boss clear records survive. Wallet, earned Power, owned pets, pen and banked packs survive. The optional recovery offer restores the lost wrappers. Leaving mid-expedition also gives up unbanked cargo.
- **Stealing is from the boss.** Players can fight together, see each other's pens and compare progress. Each player's collection, income and cargo are personal.

## 3. Combat and progression

- **One primary and up to four supports.** Start with one free position and buy the rest with cash. Slot one grants the player its kit. Each pet circles the enemy the owner hits and casts its own unlocked specials, filling downtime with MB1. Manual attacks come from the avatar. All damaging moves resolve across their own large areas. [Species sheets](pet-atlas/README.md)
- **Enemies target the avatar.** A stray attack can hit a pet caught in its footprint. Each pet has HP, a short dodge cooldown and a health bar. Return to your plot to heal a downed pet and watch its bar fill. The avatar can fight alone with the last kit at 75% damage.
- **Player Power and pet level are separate.** Training and combat raise shared Power and player level. Switching to a new pet at 10,000 Power leaves 10,000 Power available to its kit. Pet evolution improves that species' rate, multiplier and moves.
- **Pet move unlocks.** The first three inputs are MB1, E and F. Two evolutions, displayed pet Level 3, unlock the fourth move on **R**. Four evolutions, displayed Level 5, are the planned fifth-move threshold supported by the reference countdown. Q is a proposed binding. Each equipped species uses its own level and cooldowns.

## 4. Packs, duplicate pets and income

- **Collection.** The proposed World 1 balance assigns 33 pets to ten ordinary rarity rows and 44 to the Exclusive Index. The latter includes nine limited wrappers and one guaranteed featured pet. [Named odds and boss sources](world-one-pet-drops.md) The first four standard wrappers give three draws each. Legend- and Elite-grade wrappers give four. Higher wrappers use provisional counts in the catalog. Repeated species count on every draw. Each limited wrapper gives one pet. Pack Details displays the possible species and individual odds. Luck improves marked outcomes. NEW appears once per species. Claiming any of the first five completed rarity rows grants a permanent cash and Power bonus plus a sealed wrapper. Together these five rows give +45%.
- **Assignments.** One species can be the primary, fight in one support slot, earn in one pen position, or wait in the collection. Six copies still produce one resident. Moving to another position relocates it. Equipping a pen earner subtracts its rate immediately. Removing the primary promotes the earliest equipped support if present. **Equip Best** chooses for fighting. **Assign Best Pets** chooses producers. The reference example takes income from $109/s to $71/s when the $38/s earner goes out to fight.
- **Evolve.** Five owned copies qualify. One evolution raises the species level and reduces its stack by four. Six copies become two. An assigned pet keeps its role and immediately earns its new rate. A paid +1 level preserves its copy count. The reference Slugger earned $5/s at Level 1, $8/s at Level 2 and $10/s at Level 3. Evolve All processes eligible species together. The original promotes Magnetron from Level 1 ×6 to Level 2 ×2, then a later Elite wrapper adds two matching draws to produce Level 2 ×4. [Fresh evolution evidence](../17c-fresh-late.md)
- **Offline.** Assigned residents earn while the owner fights, shops or trains. On Exit, the game shows what those pets could earn while the player is away. The supplied example quotes **$26.8K/hour** and **$644K tomorrow**. On rejoin, show the actual credit once. Using 10% of eligible pen earnings for up to 24 hours is a provisional balance rule.

## 5. Shops and currencies

Cash pays for permanent improvements and consumables. Power drives character progression. Robux purchases offer specific items, benefits or shortcuts. Each has its own controls and payoff.

| Where | What the player can get |
| --- | --- |
| Training station sign | Current and next station tier, cash price and direct premium upgrade. On insufficient cash the player can continue playing or inspect a wallet top-up. Buying cash and buying a station tier are separate actions. |
| Upgrades | Six stat lines cover cash multiplier, maximum avatar HP, pack capacity, critical chance, ability cooldown and streak duration. |
| Trail stand | Fourteen planned movement-speed tiers. Equip one trail. The first is free and later ones increase speed. |
| Aura stand | Fourteen planned tiers. Equip one aura for HP and Power gain. Glow starts free at ×1.5. |
| Potion stand and Items | The recorded shop stocks Luck, Power and Health Potion I at ×1.5 for five minutes, $10K cash or 19 Robux per bottle. Repeat doses extend the timer at the same strength. A paid restock sits alongside the free stock timer. [Reference purchase and use](../17b-fresh-middle.md) |
| Main Shop and world displays | Featured pet and stock counter, four limited collections in bundles of 1/3/10, ten standard pack tiers, passes, server luck, cash products, gift buttons and odds details. A rotating physical display previews pack artwork and example pets. |
| Rebirth | First offered at player Level 10. Normal rebirth resets shared Power and player level, ends the expedition and starts the player back home with a permanent bonus. The filmed level requirements for the first eight are 10, 20, 30, 40, 50, 75, 100 and 150. The resulting multipliers are ×1.5, ×2, ×2.5, ×3, ×3.5, ×4, ×4.5 and ×5. The first seven are completed in the fresh run. Cash, species, evolution, assignments, bench tier, carry upgrades and earned boss checks survive. [Recorded rebirth ladder](../17c-fresh-late.md) |

## 6. Monetization

These amounts are **reference or proposed prices in Robux**, useful for understanding where each offer appears.

| Offer | What it buys |
| --- | --- |
| Standard and limited packs | Standard packs range from 16 to 599 with draw count shown per wrapper. Limited sets have separate bundle prices and disclose one draw per wrapper. Proposed sets are Three Tempests, Bell Tower Court, Polar Soundings and Sunfoil Guild. The featured Vortexlynx is a named guaranteed pet at 999, with 1,499 proposed shop copies and an earned mastery route. |
| Personal passes | Permanent 2× Luck at 49, 2× Damage at 189 and 2× Boss Loot at 199. Double loot uses remaining cargo capacity. The original also lists Galaxy Lord at 799 and Valkyrie at 649. Their superhero-pet equivalents are undecided. Separate server-wide 2× Luck lasts 15 minutes and costs 199. |
| Power and cash | HUD Power offers add +40%, +150% or +600% of current Power for 49/199/799 with minimum grants of 15K/60K/250K. Wallet bundles show $25K/$150K/$1M for 49/199/699. Separate Cash and Power multiplier ladders start at 3 for 2× and progress toward 128×. |
| Direct shortcuts | Paid training tiers, vendor or stat upgrades, +1 pet level by rarity, Skip Rebirth at 15/25/39/59 across the first eight steps, potion purchase/restock, and a proposed 36 for early daily claim. Skip Rebirth gives the prestige benefit without the usual Power reset. |
| Contextual offers | A proposed 25-Robux post-tutorial offer gives three Hero-grade packs with a 30-minute window. The **Forever Pack** starts with free Power and mixes cash, a named pet, a Mystery Pack and later free steps. One recorded death offers recovery of three lost packs for 19. The separate Damage pass on that screen grants damage. |
| Gifting and checkout | Choose an eligible recipient, inspect the item and price, then confirm in Roblox. Show odds for random products. Closing returns to the prior screen. A purchase, gift or recovered pack is delivered once. Provide earned routes through all ten zones and identify the tested source of each collection goal. |

## 7. What the player sees and hears

| Surface | Layout and feedback |
| --- | --- |
| Field HUD | **Top center** shows avatar HP, current objective and progress. An edge arrow points toward an offscreen objective. **Left** shows cash, rebirth readiness and Rebirth, Shop, Upgrades, Pets, Worlds and Rewards. **Bottom** shows primary, moves and cooldowns, Power, player level/XP and quick Power offers. **Right** holds the post-tutorial offer and gifts. Settings and Codes sit upper right. The center stays clear for the next warning. |
| World and combat feedback | Enemy name and HP, alert, outlined danger area and boss wind-up precede a hit. Damage numbers, crits, K.O., streak, distinct cash/Power pickups, sounds and level-up feedback follow it. The chest reveals the wrapper. Orbiting cargo and home/forward portal symbols tell the player what is at stake. |
| Pets and pack opening | Packs, Pets, Index and Items tabs. Choose how many wrappers to open, tear or tap to open, flip individual backs or Reveal All, see NEW and rarity, then Collect. Pet details show moves, species level, copies, rate, combat multiplier, use in the pen, Equip and Evolve. The selected preview can differ from the equipped pet. |
| Home and menus | Roaming pen residents carry name/rate labels. Pen management shows residents, aggregate $/s, Assign Best and Take Back. Dedicated panels cover stat upgrades, vendor previews, rebirth consequences, world progress, shop/gifts, daily and social rewards, loss/recovery and the exit estimate. |
| Visual and input style | Original, recognizable superhero animals share their defining silhouette and power effect across portrait, follower, pen and casting. The UI proposal uses navy frames, cream reading areas, teal actions, illustrated packs and named rarity symbols. Touch puts movement left, attacks right and secondary menus in a drawer. Controller gets focus navigation. Separate music/effect volume and reduced flash/motion keep critical warnings readable. |

## 8. Reasons to return

1. **Tomorrow's rewards.** The seven-day calendar cycles Hero, Mystery, two Fighter packs, a Sunfoil limited pack, Legend, Elite and a Polar limited pack, using the equivalent pet wrappers. The daily claim and actual offline cash are separate rewards. Community membership can grant a one-time Legend-grade pack. Codes support events, friends can join a run, and two public boards show Top Cash and Top Power.
2. **Reach the tenth guardian and keep improving the collection.** Record each unique qualifying clear independently of bag space, chest opening, banking or rebirth. The earlier four-court slice proposed an insignia and repeat-win packs, archive vouchers and Vortexlynx mastery. The owner still needs to decide whether those milestones belong in the ten-zone economy.
3. **Build a different team and prestige again.** A better fighting pet can reduce pen income if it was a top earner. A new earner can finance a stronger station. Another evolution can open a move, and rebirth improves future cash and Power gains. Those choices give the next expedition a purpose even after the campaign's first clear.

The [production index](README.md) links the rules, map, combat, UI, catalog, commerce, and release tests. Exact offline settlement in the source, the fifth ability’s actual binding, upper-wrapper draw counts and the two exclusive-pass pets’ adaptation remain open.
