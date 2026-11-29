# Tutorial build plan · cinematic, first pack and guided first session

[Production phase index](README.md) · [First session and training](01-first-session-and-training.md) · [Fresh opening timings](../../17a-fresh-opening.md) · [Owner decisions](../../14-superhero-pets.md)

The tutorial reproduces the *Steal a Superpower!* fresh-profile opening (Fresh 00:00–03:50) beat for beat: same order, same screen zones, same text sizes and placement, same pointer kinds and motion, same completion animation. Only the story subject and the game nouns change: our villain, our pets, our pack, our stations. Every string is our own wording. Every model, texture and effect is our own art.

Sweep reports (scratch, not evidence): `D:/Roblox/SuperheroPets/reports/tutorial-cinematic.md`, `tutorial-pack-opening.md`, `tutorial-steps-1.md`, `tutorial-steps-2.md`. Timings below were re-checked on native crops where marked **Observed**.

## Owner decisions (2026-11-28)

| Decision | Effect |
| --- | --- |
| The starter is a pack opening, not a choice of three. | Remove the three-card starter picker from the live HUD. The cinematic hands straight into a one-card pack. |
| The first pack always contains **Echowing** (Common). | Deterministic first session, like the reference's fixed Puncher. Springback and Prismhorn stay normal draws. |
| The cinematic villain is **Spire Sealkeeper**, World 1's tenth guardian. | The boss that steals the pets is the last one the player beats in World 1. |
| The tutorial target arrow keeps a **constant screen size** at any distance, as in the reference. | Documented exception to the world-UI stud-sizing rule, for the tutorial route marker only. Every other world UI keeps the rule. |

## 1. Reference flow and parity sheet

| # | Beat | Reference (Fresh) | Ours | Status |
| --- | --- | --- | --- | --- |
| 1 | Letterboxed space duel, SKIP pill | 03.4–31.0, bars 11 % top and bottom, SKIP x 46.3–53.6 %, y 81.8–88.3 %, from 04.5 | Same framing and SKIP geometry. Villain Spire Sealkeeper; hero is the player's own avatar with Echowing, Springback and Prismhorn | Observed (sweep + 00:20.5, 00:27.5 crops) |
| 2 | Beam clash lost, cards burst out, cards orbit the villain, villain collapses to a point | 16.2–31.0 | Echowing's sonic beam against the Sealkeeper's seal beam; the three pets are sealed into **pet cards** (our shared card renderer) that orbit the Sealkeeper | Observed |
| 3 | Text card on black | "Your powers were stolen..." 31.2–32.4, "Steal them back." 32.5–33.8, cap 3 % of viewport height, centred | "Your pets were stolen..." then "Steal them back." Same size, timing and fades | Observed |
| 4 | One-card pack on a violet starburst | 34.0 pack spins in edge-on, settles 34.6 at ~17 % W × 65 % H; banner drops 34.8–36.0 | Our starter wrapper through the existing `PackReveal` with the same staging | Observed (sweep) |
| 5 | Tear, single card back, flip, NEW, Collect | Tear 38.6–39.4, flip 44.8–45.0 on the vertical axis, Collect pops 45.4 | Same beats, Echowing card, our banner wording | Observed (sweep) |
| 6 | Card flies to the HUD, HUD already present, dip to black, world | Collect ~47.8 → card to left column by 48.4 → dip 48.6 → world 48.8 → objective 49.0 | Card flies to the **Pets** button; same dip; objective 0.2 s after the world | Observed (sweep) |
| 7 | "Lift weights on your bench" | 00:49–01:01; +5 at 00:56; check at 01:00.7 | "Train at your lifting deck"; completes at player Level 2 | Observed (00:50.5, 00:52, 01:00.4–01:01.6 crops) |
| 8 | "Defeat Noobs to reach Level 10" + sub-line | 01:01.2–01:16.8; sub-line "Click to punch • Press E, F for powers!" to 01:29.8; bar = level/10 | "Defeat enemies to reach Level 10" + "Click to attack • Press E, F for pet powers!" | Observed (01:03 crop) |
| 9 | "Defeat the Noob King" | 01:16.8–01:30; bar = boss damage | "Defeat the Yard Custodian" | Observed (01:26.5 crop) |
| 10 | "Grab his loot!" | ~01:30–01:32 | "Grab its loot!" (chest) | Observed (sweep) |
| 11 | "Take the portal home" | 01:32–01:58.5 (walked home) | Same wording; portal or walk both complete it | Observed |
| 12 | "Open your pack" + dimmed screen, arrow at Abilities | 02:00.8 | "Open your pack", arrow at **Pets** | Observed (02:02 crop) |
| 13 | Equip Best pointer, holder, bench upgrade, free health, free trail, free aura, Day 1 | 02:38–03:45 | Equip Best → "Put a pet in your pen" → "Upgrade your lifting deck" → "Claim your free upgrade" → "Claim your free trail" → "Claim your free aura" → Day 1 claim | Observed (fresh-1 sweep); menu-step detail in `tutorial-steps-2.md` |
| 14 | Hand-off | 03:38–03:50 daily panel opens itself, objective leaves, offers appear | Same order; offers stay hidden until the tutorial completes | Observed (sweep) |

## 2. Opening cinematic · "Your pets were stolen"

**Runtime.** Client only, local camera, a private scene built under the camera in `workspace.CurrentCamera` (no replication). The server holds the player on a neutral spawn until the profile says the starter is owned. Skip takes the player straight to the pack screen. A returning player who already owns a pet never sees it.

**Set.** Our own deep-space set above the World 1 skyline: nebula skybox band (violet → teal), 8–10 low-poly asteroids and a pale moon disc from Blender (`tools/blender_cinematic_set.py`, to write), star sprite field. The Spire's crown silhouette sits far below the duel so the location reads as ours.

**Cast.**
- Hero: a clone of the local player's character (`Players:CreateHumanoidModelFromDescription` of their own description), flying pose. Echowing, Springback and Prismhorn fly in formation at their oversized companion scale from the [pet guide](03-pet-models-rigs-and-animation.md).
- Villain: the existing Spire Sealkeeper rig (`EnemyRigs`, 14 studs) with its posed weapon and receding-crown silhouette.

**Shot plan** (reference shot → ours; times are the reference's and are kept).

| Ref shots | Time | Ours |
| --- | --- | --- |
| 2 | 03.4–04.4 | Extreme wide: hero group tiny at 19 % x, Sealkeeper at 65 % x, moon and asteroids behind. Letterbox bars in. |
| 3–4 | 04.4–05.0 | White-silhouette dash toward centre with ~20 radial speed lines; meet at 45 % x inside a dark ring. SKIP appears at 04.5. |
| 5–6 | 05.0–10.2 | Melee in ~1.2 s beats with hard cuts. Each beat is one pet's signature move against the Sealkeeper's guard: Springback **Pressure Wave**, Prismhorn **Vault of Facets**, Echowing **Echo Fan**, then the Sealkeeper's **Seal Cleave** answering. Pale-cyan afterimage clones trail the hero group. This is the "shows the gameplay" stretch. |
| 7–9 | 10.2–11.8 | Close-up over the hero's shoulder, punch into the Sealkeeper's shield, lightning arcs; ghost wings on the Sealkeeper. |
| 10–11 | 11.8–16.1 | Extreme wide, then charge: Echowing gathers cyan sonic rings, the Sealkeeper gathers magenta-gold seal glyphs (~1.9 s). |
| 12–18 | 16.2–23.7 | Beam clash: cyan sonic beam vs magenta seal beam, meet at 50 % x with a winged white flash and dark spiky ring. Stalemate to 20.5, then the seal beam pushes the meet point to the hero; intercut close-ups of the avatar (18.5), the Sealkeeper (19.75), the Sealkeeper behind its beam (21.2), push along the beam (22.75). |
| 19–20 | 23.75–25.7 | White-out. The three pets turn into face-down **pet cards** and burst outward with ~17 more face-down cards (purple spike burst, sparkles). |
| 21–24 | 25.75–31.0 | The Sealkeeper alone with a crimson aura; cards stream back and orbit as a ring of 10–12 (face-up Echowing, Springback, Prismhorn in front), ~0.5 rev/s; white silhouette flash at 29.1; collapse into a red seal point; fade to black by 31.0. |
| 25–27 | 31.0–34.0 | Text card: "Your pets were stolen..." fade in 0.3 s, swap at 32.5 to "Steal them back.", fade out 33.5–33.8. |

**Effects.** Niagara is mandatory ([game-vfx](../../../.agents/skills/game-vfx/SKILL.md)). Reuse the baked pet cast sheets for the melee beats and the Sealkeeper's baked guardian sheets for its answer. New Niagara Systems under `/Game/CinematicVFX/`, each baked to a flipbook sheet:

| System | Stages | Used in |
| --- | --- | --- |
| `NS_SpeedBurst` | gather lines → white silhouette flash → radial streaks → dark spiky ring decay | shots 3–5, 23 |
| `NS_ChargeArcs` (cyan, magenta variants) | motes pull in → jagged arcs grow → hot core → hold | shot 11 |
| `NS_BeamClash` | muzzle flare → beam body with ring ridges and white core → meet-point node with rings and crackle → push surge | shots 12–18 (beam bodies are 3D cylinders with scrolling textures; the sheet supplies the muzzle, node and crackle) |
| `NS_CardBurst` | white-out bloom → purple spike burst → four-point sparkles → drifting motes | shot 20 |
| `NS_SealCollapse` | crimson aura → silhouette flash → implosion to a point → falling sparkles | shots 21–24 |

Reduced Effects keeps every stage and the beam bodies, with fewer sparkles.

## 3. Starter pack opening

Route the existing [PackReveal](../../../src/client/ui/PackReveal.luau) with a one-draw starter wrapper whose server draw is fixed to Echowing (`OpenStarterPack`). Keep the reference staging:

| Beat | Reference timing | Ours |
| --- | --- | --- |
| Starburst hard cut, pack edge-on, spins face-on, overshoot to 18 % W × 70 % H, settle 17 % × 65 % | 34.0–34.6 | Same, our starter wrapper art |
| Banner drops tilted, swings level on two strings | 34.8–36.0 | "Pull across the seal" (existing PackReveal wording) |
| Pack sways ±3°, pointer hint travels along the top edge | 35.0–38.6 | Existing hint image |
| Tear, foil strip curls off up-left, light shafts | 38.6–39.4 | Existing foil and Niagara pack sheets |
| Card back rises, scales to 16.5 % × 55 %, wrapper drops away | 39.4–41.0 | Same |
| Banner "Flip..." + bobbing arrow + Reveal All | 42.0 | "Turn your pet cards" + "Reveal all" |
| Vertical-axis flip ~0.2 s, rarity ring, stars, rarity word drop | 44.8–45.0 | Echowing card, NEW, Common |
| "Added to your Cards!" + Collect | 45.4 | "Added to your pets" + "Collect" |
| Card flies to the HUD column; HUD already present; dip to black; world; objective | 47.8–49.0 | Card flies to **Pets**; HUD fades in under the reveal at Collect; 0.2 s dip; objective 0.2 s after |

## 4. Guided steps

One objective at a time in the top-centre panel. The panel shows a progress bar when the step has a measurable goal. Completion: bar fills, text turns lime, gold-rim flash on the bar, green check pops at the bar's right end, 0.6 s hold, then the next objective swaps in with its own bar (Fresh 01:00.4–01:01.6, Observed).

| Step | Objective (ours) | Reference | Completes when | Bar | Pointer |
| --- | --- | --- | --- | --- | --- |
| 1 | Train at your lifting deck | Lift weights on your bench | Player Level ≥ 2 | XP to Level 2 | Route + outline + arrow → own `TrainingPoint` deck |
| 2 | Defeat enemies to reach Level 10 | Defeat Noobs to reach Level 10 | Player Level ≥ 10 | Level / 10 | Route → field entrance, then the **nearest living Yard enemy**, re-targeted as enemies fall (Fresh 01:06, Observed) |
| 3 | Defeat the Yard Custodian | Defeat the Noob King | Guardian K.O. gives this player a chest | Guardian damage | Route + outline + arrow → the live guardian |
| 4 | Grab its loot! | Grab his loot! | Carried packs ≥ 1 or chest opened | — | → the court chest |
| 5 | Take the portal home | Take the portal home | Bank commits (portal or walking home) | — | → the court's return beacon |
| 6 | Open your pack | Open your pack | A pack opening completes | — | Dim + arrow chain: **Pets** button (left arrow) → Packs tile (left arrow) → **Open 1** (down arrow) |
| 7 | Equip your best pet | (no visible objective; panel open) | Equip Best or a manual primary change | — | Dim + arrow chain after Collect: Pets tab (up arrow) → **Equip Best** (down arrow) |
| 8 | Put a pet in your pen | Put a card on a holder | Any pen place occupied | — | Route → own pen dispatch |
| 9 | Upgrade your lifting deck | Upgrade your bench | Station tier ≥ 2 | — | Route → own upgrade stand |
| 10 | Claim your free upgrade | Claim your free upgrade | Max-health rank ≥ 1 | — | Dim + side arrow → **Upgrades** button |
| 11 | Claim your free trail | Claim your free trail | Any trail owned | — | Route → Trail counter |
| 12 | Claim your free aura | Claim your free aura | Any aura owned | — | Route → Aura counter |
| 13 | Claim your daily reward | (daily panel opens itself) | Day 1 claimed (+1 Relay Hero Pack) | — | Rewards panel opens; side arrow → Claim |
| — | Tutorial complete | objective leaves | — | — | Offers, rewards badge and quick-buy appear |

The objective panel and HP bar hide while any full menu is open (Fresh 02:04.4–03:01.7) and return when it closes. At the end of step 12 the panel slides up and out with no banner, the Rewards panel opens by itself, and the Rewards button, offer column and quick-buy strip appear at the same instant (Fresh 03:37.6).

Rules: steps derive from durable facts plus the step index itself, so a player who already satisfies a later fact gets credit when that step becomes current. After a death or rejoin at step 4–5 with no cargo and no pending chest, the objective returns to step 3. The step index is the only persisted milestone (`state.tutorial`; 0 = no starter, 1–13 = current step, 14 = complete).

## 5. Waypoint system (no parts)

Re-measured on Fresh 00:49.0–00:50.6, 01:03, 01:06.0–01:07.0, 01:26.5 (Observed).

| Element | Reference | Build |
| --- | --- | --- |
| Route | One straight flat strip from the avatar's feet to the target, yellow chevrons with a black outline over a dark translucent band, chevrons point at the target and march toward it, perspective-foreshortened, ~45 visible over a long run, drawn on the ground | One **`Beam`** between two **`Attachment`s parented to `workspace.Terrain`** (no `Part`). `FaceCamera = false`, attachments oriented so the width lies flat, `Width0/1 = 2.2`, `TextureLength = 1.65`, `TextureMode = Wrap`, `TextureSpeed` ≈ 2.4 chevrons/s, `LightInfluence = 0`, `Brightness` 1, `Transparency` fades over the last 4 studs. Texture `RouteChevron` (rbxassetid 101260385187113). Attachment0 follows the feet each frame; Attachment1 sits at the target's ground point. |
| Target outline | Thin yellow outline plus a faint yellow fill, visible through walls (bench seen through a pillar at 00:50.4) | One client **`Highlight`**: `OutlineColor` yellow, `FillColor` yellow, `FillTransparency` 0.82, `DepthMode = AlwaysOnTop`, adorned to the target model. Swapped, never duplicated. |
| Target arrow | Chunky yellow down arrow with black outline over the target, same screen size at 25 and ~120 studs, bobbing | **Constant-pixel** `BillboardGui` (owner exception): 46 × 46 px at 1080 p, scaled by viewport height, `AlwaysOnTop = true`, bob 0.4 studs at 1 Hz in `StudsOffsetWorldSpace`. Texture `TargetArrow` (87188351452743). Hidden when the target is behind the camera. |
| Off-screen | A clamped edge arrow appears while turning (01:24, 01:52) | Existing HUD edge arrow from `HudPointer`, now with the `TargetArrow` image. |
| HUD control | Yellow block arrow 3.1 % W × 6.9 % H, 70–100 px off the control and pointing at it, bobbing ±37 px along its axis with a ~1.05 s period. Left-pointing on the right of the Abilities button, pack tile and FREE; up-pointing below a tab, the Upgrades button and a card; down-pointing above Equip Best, Open 1 and shop FREE. Uniform ~50 % black over the whole viewport (objective panel included); only the target is cut out, with a thin yellow rim. Dim fades in over 0.6 s the first time, drops within 0.1 s on click and returns 0.3 s after a tutorial-opened panel pops in (02:00.8–03:24, sweep 2) | `Spotlight`: four dim frames (black, transparency 0.5) around a cut-out matching the control's absolute rect + 6 px, a 3 px yellow rim, the `TargetArrow` image rotated to the side given per target, bob ±37 px at 1080 p, period 1.05 s; same fades. Dim frames do not sink input, so a mis-click never strands the player. |

## 6. Objective panel and text

| Element | Reference (Fresh 00:50.5 native) | Build |
| --- | --- | --- |
| Panel | Top centre, directly under the HP bar, x 40.7–59.2 % (18.5 % of width), height ≈ 8.8 % of viewport height; rounded violet pill, lighter rim, dark outline | Same box, computed from the HUD's HP width; violet `#5B47E6` body, `#8E80FF` rim, ink outline |
| Objective text | Cap ≈ 2.8 % of viewport height, heavy rounded white, dark stroke | Same size and look (`FredokaOne`/`GothamBlack`), stroke 2.5 px at 1080 p |
| Bar | Dark track inside the panel's lower half, lime fill with a white end highlight | Same; tweened 0.25 s |
| Sub-line | Below the panel, white heavy text with black stroke, about 85 % of the objective size | Same, only on step 2–3 |
| Completion | Lime text, gold-rim flash, check pop at the bar's right end, 0.6 s hold, hard swap | Same (`ObjectiveCheck` 137822371808881) |

## 7. Files and ownership

| File | Change |
| --- | --- |
| `src/shared/Tutorial.luau` (new) | Step table: id, text, sub-line, pointer kind and target resolver key. |
| `src/server/managers/PetRoleManager.luau` | `OpenStarterPack` (fixed Echowing), `ClaimDaily`, tutorial evaluator (`session.tutorialStep`, merged like other session progress), events from bank, open, equip, attributes. |
| `src/client/tutorial/TutorialController.luau` (new) | Owns the sequence: cinematic → pack → steps; objective panel; waypoint; spotlight. |
| `src/client/tutorial/Waypoint.luau` (new) | Beam route, Highlight, constant-size arrow, target resolvers. |
| `src/client/tutorial/Spotlight.luau` (new) | Dim cut-out and side arrow for HUD controls. |
| `src/client/tutorial/ObjectivePanel.luau` (new) | Panel, bar, sub-line, completion beat. |
| `src/client/tutorial/Cinematic.luau` (new) | Camera shots, letterbox, SKIP, text card, cast staging. |
| `src/client/ui/HudApp.luau` | Live HUD hidden until the starter is owned; starter picker route removed; fixture objective stays for review. |
| `src/client/ui/HudPointer.luau` | Fixture path switches to the shared `Waypoint` (removes the Part chevrons). |
| `tools/bake_tutorial_art.py`, `tools/upload_tutorial_art.js` | Guidance textures. |

## 8. Acceptance

Pair each reference frame with a native Studio frame at comparable camera and state: 00:20.5 (clash), 00:27.5 (card ring), 00:32.0 (text card), 00:36 (pack + banner), 00:45 (flip), 00:50.5 (route to deck + outline + arrow), 01:00.8 (check), 01:03 (long route + sub-line), 01:06.5 (route to nearest enemy), 01:26.5 (route to guardian), 02:02 (dim + Pets arrow), 03:14 (pen), 03:30–03:36 (trail, aura), 03:44 (Day 1). Time control → L2, L10, guardian K.O., bank in an unpaid run against the existing targets (27 s, 41 s, 70 s from control).

## 9. Open

- The reference drag-to-tear may be player-driven or scripted; ours stays player-driven (existing PackReveal).
- Starburst ray count (16–22) and rotation speed are estimates.
- What the reference's "Upgrade your bench" bar measures (holds ~80 % until purchase) is unknown; ours shows wallet / price.
- Whether the reference dim blocks clicks is not observable; ours lets clicks through.
- Cinematic Niagara systems are new authoring work; until baked, the shots run with native placeholder layers and stay **open**.
