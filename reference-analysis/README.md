# Steal a Superhero Pet — design and gameplay references

**Start with the [confirmed superhero-pet direction and pet footage](14-superhero-pets.md), then the [production specification](build/README.md).** The pet chapter records the changes to combat, training and the home plot. The production chapters specify the four-region game, superhero pet collection, character-only enemy targeting, pen economy and release tests. The [project instruction](../AGENTS.md) records when to ask the owner for footage.

**A** is the [11:48.40 expedition recording](../BaseGameReference.mp4), covering the Level 1 start, three expeditions, two successful returns and a death in Frozen Peaks. **B** is the [32.67-second training recording](../GameReference2.mp4), covering character Levels 35–38, bench tiers 20–23 and three native purchase prompts. **Exit** is the [user-supplied departure screenshot](evidence/exit-offline.png), which advertises offline card production. **Pet** is the [1:42 companion and pen recording](../PetReference.mp4). **C** is the [3:12 placement and evolution test](../BaseGameReference2.mp4). The [Passes storefront](evidence/passes-listing.png) adds five listing names and prices. VacuumBrainrot contributes architecture and tooling references in the build sequence.

## The decision that holds the game together

**Fresh** is the [40:58 fresh-account playthrough](../GameReferenceFresh.mp4). Start with the [World 1 progression guide, chart and boss ladder](17-fresh-world-one-progression.md) for the opening without the +5K claim, six distinct boss clears, seven rebirths and the seventh boss encounter. The first two clears precede paid boosts. The [recording checklist](16-recording-checklist.md) reflects the tests this footage settles.

At **A 02:48**, the player has a Rookie Pack beside a home portal. Returning produces three cards. The player equips the newly drawn Brawler and puts their starter Puncher on a cash holder. At **A 10:19**, the same player has three packs and crosses into the snow instead. At **A 11:36**, all three are lost. The arena exit offers two visible destinations with different consequences. That decision gives meaning to carrying capacity, boss difficulty, movement speed, and home income.

There is another consequential choice at home. At **08:14–08:15**, Equip Best pulls Frostbite off its holder for combat. Base income falls from **$109/s to $71/s**, exactly Frostbite’s advertised rate. A card can change both what the player does in a fight and what the player gives up to do it. Build and playtest these two decisions together before using the number of zones or cards as a measure of completeness.

## Navigate by question

| Question | Chapter |
| --- | --- |
| Which additional attributes matter for a Roblox release, and how would we measure them? | [01 · Roblox research and evaluation criteria](01-roblox-research.md) |
| What happened, in what order, and where can I verify it? | [02 · Timestamped viewing log](02-viewing-log.md) · [Selected reference frames](evidence/README.md) |
| What does the player actually repeat? How quickly did this player progress? | [03 · Core loop, risk and progression](03-core-loop-and-progression.md) |
| Where do controls, objectives, feedback and menus sit? | [04 · Interface and reward feedback](04-interface-and-feedback.md) |
| What does the game sell, when does it ask, and what prices were visible? | [05 · Monetization](05-monetization.md) |
| How are the hub, fields, boss courts and gates laid out and populated? | [06 · World layout, object population and art](06-world-and-art.md) |
| What distinguishes regular enemies, bosses, attacks and difficulty spikes? | [07 · Enemies and combat](07-enemies-and-combat.md) |
| How do packs, cards, holders, upgrades and currencies interact? | [08 · Collection and economy](08-collection-and-economy.md) |
| What does the tutorial teach, and what could bring players back together? | [09 · First session, social play and return](09-onboarding-social-and-return.md) |
| What should a first playable build demonstrate, and which rules need another capture? | [10 · Build sequence and open questions](10-build-sequence.md) |
| What can the recording establish about sound? | [11 · Audio evidence](11-audio.md) |
| What feedback does each pickup, gain, refusal, milestone and menu action produce, and how should ours look, move and sound? | [Feedback effects catalog](build/phases/15-feedback-effects-catalog.md) |
| What do higher-tier benches cost, how fast do they train, and what do the Power purchase buttons actually open? | [12 · Second recording, time log and native offer details](12-second-recording.md) |
| What appears on Exit, how do the two forecast figures relate, and how should a return be credited? | [13 · Exit and offline income](13-exit-and-offline-income.md) |
| How do superhero pets change combat and the home plot? | [14 · Pet footage and confirmed project direction](14-superhero-pets.md) |
| Can duplicates earn separately, what does fusion consume, and which move unlocks at Level 3? | [15 · Manual placement, successful evolutions and move unlocks](15-duplicate-placement-and-evolution.md) |
| What should I record next in the superhero game? | [16 · Prioritized recording checklist](16-recording-checklist.md) |
| How does a fresh player progress through the World 1 bosses, farm for rematches and prestige? | [17 · Full-session progression](17-fresh-world-one-progression.md) · [Opening](17a-fresh-opening.md) · [Middle](17b-fresh-middle.md) · [Late](17c-fresh-late.md) |
| Where are the build rules, content, release sequence and verification cases? | [Production specification](build/README.md) |

## How to read the evidence

Chapters 02–11 use elapsed **mm:ss in A** unless they explicitly name a later source. Chapters 12, 14 and 15 each restart the clock at 00:00 in their own recording. A was sampled every four seconds plus closer, native-resolution inspection of prompts, transitions and fights. B was sampled every quarter second with native crops around changing prices, payouts and purchase dialogs. Pet was sampled every three seconds, with additional detail frames around the fight, reward and camp tutorial. C was sampled every two seconds across its full duration with native-resolution inspection around assignments, fusion, purchase and ability changes. The [atlas](evidence/README.md) includes excerpts from all four videos and both supplied stills.

- **Observed** means visible behavior, a displayed number, or a UI claim. A price is the offer shown to this player. A listed benefit is the game’s wording until a result is observed.
- **Inferred** means an interpretation such as why a portal is beside a chest. The associated observation is provided so the interpretation can be challenged.
- **Build proposal** means a suggested implementation, playtest or instrumentation decision for the new project. Thresholds, content and technical choices remain available for discussion.

The clip starts over a previous card reveal and briefly returns to Roblox Home. The Level 1 start around 00:05 is a useful onboarding case. Prior familiarity, the free shop claim and time spent browsing all affect its pace. The footage gives no population retention, revenue, device-performance or backend data. The filmed runs show NPC combat and pack loss. The owner confirmed that stealing means taking a pack from a boss. Expedition cargo and pen ownership remain personal.
