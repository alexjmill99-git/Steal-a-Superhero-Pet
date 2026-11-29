# Mob wardrobe review and catalog research

Review of the 22 dressed enemy rigs in [EnemyRigs.luau](../../../src/server/enemies/EnemyRigs.luau) against the reference mobs, 2026-11-27. All 22 were built through the normal `EnemyRigs.Build` path in the project place, stood in one lineup and photographed head-on at mob height. Catalog candidates were pulled from the Roblox Marketplace search, and eight replacement outfits were trial-built from `HumanoidDescription` and photographed the same way. **Applied 2026-11-28:** the trial looks are now in `EnemyRigs.luau` for Pusher (plus the shared Yard work jeans on Sweeper, Charger and Yard Custodian), Relay Scout, Dune Salvager, Rime Acolyte, Filter Scavenger, Relay Marshal and Rime Astronomer. **Second pass, 2026-11-28:** the remaining six looks were rendered and applied. [Second pass evidence](../../evidence/mob-wardrobe-second-pass.jpg)

| Look | Applied |
| --- | --- |
| Sweeper | No shirt: teal torso body colour, bare yellow arms, work jeans, keep the arm shield. This removes the purple-hemmed 2010 Teal Shirt. |
| Vent Stoker | Keep the magma/lava suit, add Demon Horns (black) 17134038186, drop the welding mask so the face shows, as on the reference Magma Imp |
| Surge Lineman | Electrician Outfit (Top) 13657212213, Plain Black pants, Yellow Hard Hat 12717297821, Blue Lightning Bolt Wings 132794459079105 (Back) |
| Sunwell Regent | Sultan's vizier 6444688342, Black Dynasty Turban 90774840131447 (replaces the sun crown), keep the mantle and staff |
| Furnace Warden | Keep the magma suit and welding mask, add black horns, and replace the back shield with Dark Cape 18323782791 for the trailing silhouette |
| Purge Overseer | Black Hazmat [+]/[-] 6567674418 / 6567679802, Plague Doctor (hooded) 117185842780767, keep the Oxygen Tank. The beaked mask 14487801378 sat off-centre on the bald head and was rejected. |

All 22 templates build from the catalog at their Roster heights in Play. The Charger is unchanged. The zone 8–10 looks were replaced by authored designs on 2026-11-28, listed [below](#zones-810-authored-looks-2026-11-28). Gilded Conductor's off-sale Gold Visor still loads.

**Head scale fix, 2026-11-28:** `finish()` multiplied the Head `SpecialMesh.Scale` by the rig scale after `Model:ScaleTo`. `ScaleTo` already enlarges the Head part, and a Head-type mesh renders relative to its part, so every rescaled rig drew its head `scale` times too large. Guardians were affected most, at 1.5–2.3×, and their hats sank inside their heads (the earlier "invisible" Astronomer hood was partly this). The extra multiplication is removed. Measured in Play: after `ScaleTo(2)` the Head part is 4×2×2 and the mesh stays 1.25, so it renders in proportion. Roster heights and nameplate anchors are unchanged, because `measure()` already assumed a correctly scaled head. Roblox's documentation describes Head-mesh scaling only as non-standard and not to be relied on, so re-check this with a capture after engine updates. [Applied lineup and head test](../../evidence/mob-wardrobe-applied.jpg)

Evidence: [current lineup](../../evidence/mob-wardrobe-current.jpg) · [trial outfits](../../evidence/mob-wardrobe-trial.jpg) · reference [field mobs](../../evidence/enemy-mobs-launch.jpg), [guardians](../../evidence/enemy-guardians-launch.jpg) and [later World 1](../../evidence/enemy-looks-later-world-one.jpg). The catalog contact sheets used for the research are in `D:\Roblox\SuperheroPets\wardrobe\search\`.

## What the reference does

Each field family is **one familiar Roblox character type that matches its biome**, built from one shirt, one pair of pants and zero to two accessories. You can name the type before you can read the nameplate:

| Field | Reference family | What makes it readable |
| --- | --- | --- |
| Ruins | Puncher / Slugger / Brawler Noob | Yellow skin, bare yellow arms, plain light torso, green legs. Only the torso color changes between the three. |
| Forest | Bacon Hair | Brown swept hair, pale blue open jacket, white shirt, dark jeans. The hair alone identifies the group. |
| Desert | Desert Raider | Low cap, all-over pale camo shirt and pants, dark chest straps. |
| Frozen Peaks | Frost Ninja | Black ninja clothing with cyan marks, pale face, dark head ornaments. |
| Volcano | Magma Imp | All-over red ember print on shirt and pants, small dark horns. |
| Toxic Wasteland | Toxic Scavenger | Yellow protective suit with dark panels and a dark face opening. |
| Thunder Peaks | Valkyrie | Blue headpiece, dark clothing, bright trim. |

Each guardian is a member of its field family, scaled up, with **one rank item** on the head: crown and crossed hilts (Noob King), cowboy hat and bandana (Outlaw), helmet and gold armbands (Sand Sultan), Dominus-style hats (Frigidus, Infernus, Vespertilio, Aureus).

Three rules follow from that, and our current wardrobe breaks all three:

1. **The biome comes first.** A desert mob looks like a desert, a frost mob looks like a frost mob.
2. **The whole body is covered by textured clothing.** Plain single-color shirts appear only on the deliberately basic starter Noobs.
3. **Every head has something on it** (hair, cap, hood, mask), except on the starter Noobs.

## What is wrong with ours

The wardrobe was chosen by matching catalog names to words in the [rig spec](08-enemy-rig-buildouts.md), such as "work jacket", "khaki" or "white hood", without checking how the items render. Several items look nothing like their names.

| Look | Problem seen in the lineup | Severity |
| --- | --- | --- |
| **All Yard looks + Yard Custodian** | "Plain Dark Blue Pants" (5973084159) renders **royal blue**, not navy, so the legs read as a default body color rather than work trousers. | High |
| **Pusher** | "[NTRILNEM] Work Jacket Cream" is a **beige blazer with a necktie** and black sleeve stripes. It reads as an office worker. The two elbow pads are hidden inside the sleeves. | High |
| **Sweeper** | The 2010 Roblox "Teal Shirt" shows a **purple hem**. The arm shield is barely visible head-on. | Medium |
| **Charger** | Acceptable: orange tee and gold shoulder armor. | Low |
| **Relay Scout** | The bright cyan hoodie reads as streetwear. Nothing says forest. The radio pack can't be seen from the front, and the head is bald. | High |
| **Dune Salvager** | "khaki shirt" is an **olive-green graphic tee with a tree print**. "khaki pants" render pale grey with sneakers. The toy shovel on its back is **cyan plastic** (its mesh is named "Skiis"). Only the pith helmet fits. | High |
| **Rime Acolyte** | "Plain Dark Blue Pants (2)" renders **bright royal blue** under a black hoodie, which is the worst color clash in the set. The cyan scarf hides the face. There is no ninja or frost read. | High |
| **Vent Stoker** | The lava suit works. The welding mask hides the only face. Acceptable. | Low |
| **Filter Scavenger** | "Hazmat [+]/[-]" renders **white**, not yellow. Only the hood is yellow. The reference family is yellow. | High |
| **Surge Lineman** | A plain dark-blue shirt and blue cap read as a generic placeholder with no storm theme. | Medium |
| **Rime Astronomer** | Plain purple shirt and pants. "White Hood" (13850483264) actually renders as a **black hood**, which disappears against the navy head. The result reads as a **purple Noob with a navy head**. This is the worst look in the set. | High |
| **Relay Marshal** | Teal double-breasted coat on a bald head, with no hat. It reads as a doorman or toy soldier, not the Outlaw-role marshal. | Medium |
| **Sunwell Regent** | Reads as royalty, but the uniform carries a **pirate skull** print and nothing says desert. | Medium |
| **Purge Overseer** | Plain grey shirt and pants with a medieval hood: generic. | Medium |
| **Furnace Warden, Gilded Conductor, Yard Custodian** | Acceptable. Gilded Conductor's Gold Visor (134087261) is an **off-sale limited** item. | Low |
| **Fixtures (Brace Warden, Sight Surveyor, Seal Bearer and their guardians)** | Plain colors throughout, and a magenta top hat unrelated to any biome. These slots are unfilmed, so they are lower priority. | Low |

Across the whole set, **11 of 22 looks rely on flat "Epic People Gang" plain shirts and pants**. No ordinary mob has hair, and every face is the default smile. Together these make most rigs read as unfinished placeholders.

## Direction

**Recommended:** keep our names and the family concepts in the [rig spec](08-enemy-rig-buildouts.md), and dress each family as the **familiar Roblox character type of its biome**, as the reference does. Do not reuse the reference's own items:

| Family | Read at a glance |
| --- | --- |
| Yard workers | Noob laborers: bare yellow arms, plain tee, dark work jeans, one tool piece each |
| Relay Grove | Forest ranger: green ranger shirt, fur-trimmed green hood, pack with aerial |
| Sunwell Basin | Desert scavenger: tan camo, shemagh with goggles, bandolier |
| Rime Array | Frost ninja: black-and-ice ninja wrap, white-banded mask, katana on the back |
| Volcano | Magma stoker: ember suit, small dark horns |
| Toxic Wasteland | Yellow hazmat: matching yellow suit, hood, respirator |
| Thunder Peaks | Storm lineman: dark electrician gear with yellow trim, lineman helmet |

Avoid copying the reference's look item for item. The black/white kanji ninja set (1126247602 / 5858643380) is what the reference's Frost Ninja and Dominus Frigidus wear, and the Dominus hats belong to its bosses. Also avoid real-world insignia, such as the US flag patch on desert camo 3518100863, and licensed characters, such as Marshmello and Star Wars shirts.

## Proposed items

**Trial** means built and photographed in Studio ([trial outfits](../../evidence/mob-wardrobe-trial.jpg)). **Candidate** means chosen from the catalog thumbnail only and still needs a render check.

| Look | Shirt | Pants | Accessories | Status |
| --- | --- | --- | --- | --- |
| Pusher | None: cream torso body color, bare yellow arms | Work Jeans 16187151075 | Tool Belt 12127743738 (Waist) | Trial: reads as a Noob laborer |
| Sweeper | Plain teal tee (replace 382537702) | Work Jeans 16187151075 | Keep the arm shield | Candidate |
| Charger | Keep Plain Orange 5962445924 | Work Jeans 16187151075 | Keep the shoulder armor | Candidate |
| Relay Scout | Park Ranger [+] 6360872845 | Plain Black 5973081393 | Forest Green Everest Hood 13514903848 (Hat), keep Tactical Radio Backpack 9240208744 | Trial: reads as forest |
| Dune Salvager | Desert Camo [+] 10934858481 (the trialed 3518100863 has a flag patch) | Desert Camo [-] 10934862919 | White Desert Shemagh w/ goggles 112084899010159 (Hat), keep Bandolier 135998813241011, drop the pith helmet and toy shovel. The rig now has no spade; the rig spec's held spade would need a hand-made extra. | Applied with the flag-free set 10934858481/10934862919 (the trial used 3518100863/3518107019) |
| Rime Acolyte | Sovereign Ninja Warrior 80040455660392 | Ninja Pants 2652275639 | Ninja Mask, white band 15945168307 (Face), Katana 14312132070 (Back) | Trial: strongest read in the set |
| Vent Stoker | Keep magma 9006527896 | Keep Lava 6055970459 | Black Demon Horns 17134038186 (Hat). The red horns 7136615561 rendered as a red blob and were rejected. Consider dropping the welding mask. | Candidate |
| Filter Scavenger | Yellow Hazmat [+] 4780702963 | Yellow Hazmat [-] 4780710402 | Keep Yellow Hazmat Hood 6201721923 and gas mask 13582668018 | Trial: matching yellow set |
| Surge Lineman | Electrician Outfit (Top) 13657212213 | Plain Black 5973081393 | A yellow lineman helmet is still needed: no good result yet | Candidate, needs search |
| Yard Custodian | Keep Construction-Worker 14044679440 | Work Jeans 16187151075 | Keep the hard hat and plates | Candidate (pants only) |
| Relay Marshal | Ranger Coat + 5852884145 | Plain Black 5973081393 | Ranger Hat 13335289 (Roblox classic, 23k favorites), keep the Lantern 7747978279 and paddles | Trial: reads as a frontier marshal |
| Sunwell Regent | Sultan's vizier 6444688342 or Sultan + 15009732040 | Plain Black | Black Dynasty Turban 90774840131447, keep the mantle and staff | Candidate |
| Rime Astronomer | Blue star classic wizard 126820822734007 | None: navy leg body color | Ice Blue Hood 91513557647215 (Hat), keep Sable Saturn Rings 80940561797422 | Trial: dark face inside the ice hood |
| Furnace Warden | Keep Magma 4191579376 | Keep Lava 3227321825 | Dark Cape 18323782791 (Back) for the reference's trailing silhouette, plus black horns | Candidate |
| Purge Overseer | Black Hazmat [+] 6567674418 | Matching black pants | Plague Doctor mask 14487801378 (Hat), keep Oxygen Tank 4904336432 | Candidate |
| Gilded Conductor | Keep | Keep | Replace the off-sale Gold Visor if it ever fails to load | Low priority |

## How to dress mobs from now on

- **Render before you commit.** Build the look, stand it beside the avatar and photograph it head-on and side-on at 25 and 60 studs. A catalog name or thumbnail is not evidence. "White Hood", "khaki shirt", "Dark Blue Pants" and "Hazmat" all rendered differently from their names.
- **R6 limits.** Only classic Shirt and Pants render on R6; layered clothing does not, which matches the current code. Where a shirt's sleeve area is transparent, the arm body color shows through. Use that for the Noob family's bare yellow arms. Prefer **matching [+]/[-] sets from one creator** so the torso and legs share a palette.
- **Ownership and availability.** NPCs can wear any catalog asset through `HumanoidDescription`, including off-sale items, and the game owner does not need to own them. However, user-made items can be moderated away, and the build currently fetches the catalog at runtime, falling back to an undressed rig. Prefer Roblox-made or high-favorite items. Once the looks are approved, **bake the dressed templates** into the place (ServerStorage) so a catalog outage or slow fetch never spawns an undressed mob.
- **Audit by loaded name.** The accessory instance name that loads can differ from the catalog name. For example, the shovel loaded as "Skiis", the White Hood as "Black Hood" and the Hard Luck Adventurer as "BlackZenithCap". Log the loaded name next to each id in the `EnemyRigs.luau` header, and flag any mismatch for a visual check.
- **Heads.** Give every non-Noob family hair, a hood, a cap or a mask. Consider one distinct classic face per family instead of the default smile everywhere.

## Status

- Comparison against reference footage: **Observed** for the opening four fields and the three later fields shown above. Zones 8–10 are unfilmed, so their parity with the original stays **Open** ([open questions](../../parity/open-questions.md#enemy-outfits-beyond-thunder-peaks)). Their looks follow the authored targets [below](#zones-810-authored-looks-2026-11-28).
- Wardrobe for zones 1–7: **Applied** at the owner's request and render-checked (first and second pass). Zones 8–10: **Applied** as authored looks on 2026-11-28 and checked in Play on the cloud place (version 167).
- Applied looks: see the note at the top. Previous file backed up at `D:\Roblox\SuperheroPets\backups\EnemyRigs.2026-11-28.luau`.

## Zones 8–10 authored looks (2026-11-28)

**Authored, owner decision 2026-11-28.** Zones 8–10 have no footage, so these looks follow the targets in the [zones 5–10 design brief](../production/world-one-zones-5-10-design.md#zones-810--authored-designs) and the three rules above. They replace the six "fixture" rigs; the fixture notes earlier on this page and in the Status list are superseded. Reference parity stays **Open**. Each zone is one family: the mob carries the family pieces, and the guardian is the same family scaled up with one Dominus-style rank item.

| Look | Items (asset id, as loaded) | Why |
| --- | --- | --- |
| **Brace Warden** (zone 8 mob) | Steel Plate Armor [+] 1022323497 / [-] 1022323352 (Grand Forge, matching set); Crusader Great Helm 7730749857; Great Helmet Crest - Yellow & Blue Wings 16924876665 (made for great helms); hand-made navy tower shield on the left arm | Full textured plate on every limb. The crest's navy feathers and amber horns repeat Bulwark's banner navy and amber braziers, so the sentry reads as part of the fortress. The shield is navy with amber bands and an iron rim and boss. |
| **Buttress Colossus** (zone 8 guardian) | The Warden's plate set; Dark Iron Dominus 121684262079074 plus 2D Dominus Eyes - Gold (V2) 15270630765 (rank: iron Dominus helm with amber visor); Medieval Knight Pauldron - Left 88918265972954 and Right 75932208519397; hand-made pair of tower shields turned 17° outward | The same knight scaled up into a siege knight. The two shields form the shield wall that *Buttress Drive* and *Twin Press* push forward. |
| **Sight Surveyor** (zone 9 mob) | Blue star robe shirt 12778695648 / pants 12778697476 (gold stars on navy); Starry blue wizard hood 17187337578; Steampunk Goggles 82037176420601 (brass, blue lenses); Celestial Pirate Telescope&Compass 129570808902177 at the belt | Astral cartographer: navy hooded robe with gold stars, brass goggles, telescope. Gold stars, brass and a pointed hood keep it apart from the Rime Astronomer's white-star robe and ice hood. |
| **Meridian Seer** (zone 9 guardian) | Celestial Robe 87322218698834 / Celestial Robe Bottom 107721089816622 (navy, gold trim, crescent moon, flowing white under-robe); Galaxy Cartoony Dominus 92879723648080 (rank: violet astral crown with a floating ring, 6k favourites); hand-made orb staff with a violet Neon orb | A towering oracle in a flowing starry robe. The violet galaxy crown and lavender orb carry Meridian's crystal glow. |
| **Seal Bearer** (zone 10 mob) | White_Gold_Armor 5122533539 with White Gold Armor pants 3711976410; Golden Helm Gold Knight Helmet 97145346698984 (gold, winged); White Feather Purity Wings 6503401221; hand-made seal shield | Winged temple guard in white plate with gold trim. The shield is a marble disc with a gold rim and ring and a glowing seal boss, the zone's seal-disc motif. |
| **Spire Sealkeeper** (zone 10 guardian) | The Bearer's armour; Angel Dominus 105882274117929 (rank: white hood, gold visor, halo); Angelic Six Wings 16749115002; Radiant Halo in gold 105692827289065 behind the head; the Bearer's seal shield | Seraph warden: six white wings, radiant crown and halo, and the family's white-and-gold plate and seal shield. |

**Hand-made pieces.** Catalog arm shields (Shoulder accessories) ride edge-on along the R6 arm and disappear head-on, as the trials showed for Classic Shield on Left Arm 132623156507428 and Trench Pilgrim's Shield 136326974827392. Every shield here is therefore hand-made and noncolliding, built through the existing `extras` path: tower shield 6 parts, seal shield 4 parts, orb staff 3 parts. `makePart` now also accepts `shape = "Ball"` for the orb. The Seer's `CastSocket` sits on the orb, so *Meridian Sight* and *Falling Markers* can start from the staff head. The other five keep the default hand socket.

**Rejected after rendering.** White & Gold Armor 10552827164 has a skull on the chest. Angelic white knight 18567057541 renders grey-green. Gold+white Maiden armor 8913577729 reads as a gold skirt. Shako Pompom Plume, Yellow 16481549139 made the Warden 8.5 studs tall. Steampunk Goggles 5221323571 cover one eye only. Nebula Galaxy Lord Dominus 79997586214175 hides the ring. The bronze Dominus 105672777135044 reads bronze rather than iron. Angel Dominus 15930127798 renders as white hair. Gold Diamond Sovereign Dominus 88496498846294 has horns that read as demonic.

**Checks.** In a private duplicate built from the checkout, `EnemyRigs.Build` built all 22 templates from the catalog at their Roster heights (`EnemyRigSource = catalog`). In Studio Play, `Workspace.EnemyActors` held all 22 templates with `EnemyRigSource = catalog`. Every accessory on the six new rigs is welded with zero gap between its Handle attachment and the matching body attachment. Each `NameplateAnchor` sits 0.15–0.29 studs above the dressed top, and the plates clear the crest, hood, helm and Dominus crowns at combat distance. The Spire Sealkeeper's halo touches the bottom of its health bar from a low camera.

**Open.** The Brace Warden lands on its Roster height of 5.6 only at the 0.85 scale clamp, because the crest adds about one stud, so its body is smaller than the Surge Lineman's. A Roster height of about 6.3 would give a scale of about 0.96. That file belongs to another owner. Comparison with the reference remains Open.

Evidence: [lineup and three-quarter checks](../../evidence/mob-wardrobe-zones-8-10.jpg) · [live in zones 8–10, Play](../../evidence/mob-wardrobe-zones-8-10-live.jpg). Catalog contact sheets, trial rounds and captures are in `D:\Roblox\SuperheroPets\wardrobe\late\`. The previous `EnemyRigs.luau` is backed up at `D:\Roblox\SuperheroPets\backups\w1-enemy-looks\EnemyRigs.pre-late-looks.luau`.
