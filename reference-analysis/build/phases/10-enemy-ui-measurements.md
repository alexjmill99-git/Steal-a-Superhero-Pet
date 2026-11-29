# Enemy UI measurements from the recordings

Use these frames when building the [enemy encounter handoff](09-enemy-implementation-handoff.md). **Measured** values are visible paint bounds from the videos. **Build** values are starting dimensions for our game. The recordings show the rendered result. The original GUI hierarchy, font asset, camera distances, cutoff settings, exact color thresholds and source property values remain open.

## Read the frames at the right scale

Recording A is 3430 × 1438 pixels and Fresh is 3432 × 1428. The two UI sheets use native-resolution crops with no resizing. Open the files at 100%. Each brass bracket marks the sampled target's outer HP track. Read its width and height including the outline, excluding the title, warning and hit tally. Allow about ±2 native pixels on a clear edge and ±3 on distant, occluded or bright edges. A compressed six-pixel glyph cannot settle a typeface. The earlier wardrobe sheets enlarge each character by a different factor and serve the costume review. [Launch UI crops](../../evidence/enemy-ui-launch.jpg) · [Later UI and state crops](../../evidence/enemy-ui-later-and-states.jpg)

Use the body in the **same frame and at the same depth** as a second ruler. On the launch shots the bar is roughly **0.85–1.0 times the projected mob height**, and **0.68–0.75 times the projected guardian height**. Use the soles and the top of the fixed costume, excluding alert icons, particles and shadows. Poses and raised feet introduce some uncertainty. In A 02:29.5 the nearer Puncher has an approximately 88-pixel bar and the farther Puncher in the upper right has an approximately 68-pixel bar. A single fixed screen width loses that relationship.

## Launch nameplates

The paint column gives approximate **HP track width × height / title glyph height** in source pixels. Glyph height includes the dark edge. A notice can obscure part of a title. The last two columns give the proposed **track width × height in studs** and the **camera cutoff in studs**. Every named actor uses the two-row layout described below.

| Our actor | Recorded target and view | Paint, px | HP visible in the sample | Build track, studs | Cutoff |
| --- | --- | ---: | --- | ---: | ---: |
| Pusher | Puncher Noob Lv.1 · A 02:29.5, nearer Puncher | 88 × 13 / ~10 | 12 / 12. Alert crosses the title. | 4.55 × 0.68 | 52 |
| Sweeper | Slugger Noob Lv.1 · A 02:31, right runner | 173 × 27 / ~18 | 12 / 12. Clear white numbers over full green. | 4.75 × 0.71 | 52 |
| Charger | Brawler Noob Lv.1 · Fresh 01:13.4, foreground | 154 × 24 / ~16 | 5 / 12. Yellow fill ends left of center and exposes the dark track. | 4.75 × 0.71 | 52 |
| Relay Scout | Bacon Hair Lv.12 · A 05:24, right of center | 96 × 15 / ~10 | 343 / 343. The pursuing neighbors have separate plates. | 4.60 × 0.69 | 58 |
| Dune Salvager | Desert Raider Lv.25 · A 09:14.5, beside pale wall | 92 × 14 / ~10 | 1.4K / 1.94K. Both values stay centered as fill recedes. | 4.75 × 0.71 | 62 |
| Rime Acolyte | Frost Ninja Lv.54 · A 11:18, uncoated runner | 93 × 14 / ~11 | 110K / 110K. A neighboring target carries its own hit tally. | 4.90 × 0.74 | 64 |
| Yard Custodian | Noob King Lv.5 · A 02:41.6, avatar at his feet | 300 × 42 / ~27 | 150 / 150. Crown and name share one line. | 6.30 × 0.88 | 95 |
| Relay Marshal | Outlaw Lv.18 · A 05:41 | 167 × 23 / ~15 | 4.5K / 4.5K. Brim visible just under the bar. | 6.55 × 0.92 | 105 |
| Sunwell Regent | Sand Sultan Lv.35 · A 09:38, entering court | 96 × 13 / ~9 | 46.5K / 46.5K. Dark costume against the bright doorway. | 6.90 × 0.97 | 150 |
| Rime Astronomer | Dominus Frigidus Lv.60 · A 11:33.7 | 158 × 22 / ~14 | 1.51M / 1.52M. Warm title and dark edge above the pale hood. | 7.70 × 1.08 | 155 |

![Native launch plate crops and width brackets](../../evidence/enemy-ui-launch.jpg)

## Anatomy of one plate

| Element | Seen on screen | Build and placement |
| --- | --- | --- |
| Stable stack | A short title is centered immediately above a rounded, horizontal HP track. The track sits immediately above the head or hat. The background around the two rows is clear. | Anchor the stack over the center of the head at rest, clearing the highest fixed costume piece. Keep the bottom of the track about 0.02–0.04 track widths above it. Use the same attachment and physical gap across idle, run and hit poses. |
| Name, rank and level | Ordinary names are warm pink with a dark edge, followed inline by a gold level. A small crown precedes the warm orange/gold guardian name and level. At close range the King’s title occupies about five-sixths of his track width. Long titles can extend just past the ends. | Use one bold line with an independently colored level run and an inline brass crest for guardians. Start with a title box 1.20 track widths wide. Target painted glyph height around 0.10–0.12 track widths for ordinary names and 0.08–0.10 for guardians. Center the **whole** title including crest and level. Check the longest localized name at the same body size. |
| Track, fill and numbers | Slugger’s near track is about 6.4 times wider than tall, the King’s about 7.1. Both have capsule ends, a dark thin outline and a brighter upper fill. White digits have their own dark outline. On King, digits including their edge are about 22 px high inside a 42 px track. | Keep a fixed outer rim. Mask or round the fill inside it, growing from the left by clamped current/max HP. Keep digits centered across the **whole** track at roughly 55–70% of track height. A 5/12 bar must keep a readable 5/12 even over the empty side. Start the outline at ~6–10% of track height. Build the rim as nested proportional shapes so it recedes with the body. |
| Notice and aim | At A 02:29.5 the nearer Puncher’s separate upright exclamation is about 28–32 px wide and 55–60 px tall beside an 88 px track. It can momentarily cover its own title. At A 02:39.8–02:41 the guardian flashes and projects a ground lane. | Give the alert a separate center anchor. Start at 0.33 track widths wide and 0.65 high. Our first placement leaves the title visible below the icon. Show it at notice or wind-up, clear it on lock/recovery as directed by encounter state. Keep the floor warning at the caster's feet with its own facing and lifetime. |
| Hit, crit and accumulated damage | A 10:13.5 shows **×70** above **45.6K** immediately to the right of the Sultan’s bar, while **924 / 46.5K** stays inside it. In the native crop this track is about 168 × 23 px. The right column starts about 5–8 px beyond it and is roughly 68 px wide at this value. A single impact or larger orange crit can appear over the target. | Anchor a separate two-line tally at the track’s right edge with a starting gap of 0.04 track widths. Use a compact light count above a larger brass total. Individual hit values rise and clear. Use the accepted damage result and key the tally to owner, enemy and spawn generation. A player’s multi-enemy streak has its own position and timer. |
| K.O., loot and respawn | At A 02:42–02:43.5 the collapsing King gives way to a chest. Fresh 01:30.5 shows a small crown/name, a larger countdown reading 1:39 and a slim warm track at the court mark. The crop shows about 230 px across the text and 144 × 12 px for the track. | Remove the live title/HP/alert on defeat, show a brief K.O., then attach the respawn display to the court marker. Size its timer line to about 1.6 times its progress track width. Give the countdown the guardian cutoff. Carrier count follows the carrier and the chest prompt follows the chest. Use the server deadline for the clock and reset on the next generation. |

The proposed art uses the project's dark ink for edges, a distinctive warm color for ordinary names, brass for guardian rank and level, and pale numbers over the track. Keep full health green. The observed 5/12 and 924/46.5K examples support a yellow middle and red low end. For a first pass use green above 60%, yellow from 25–60%, red below 25%, and an empty fill at zero. Those breakpoints are **proposals**. Use the unrounded ratio for the fill and compact both printed numbers independently. [Project typography and palette](../03-interface-and-restyle.md) · [Combat sequence](../../07-enemies-and-combat.md)

## Later recorded enemies

Fresh shows the same title/level and current/max stack at later magnitudes. The first two columns are reference only. Widths include the exposed dark part of a damaged track. Keep these as long-number and distance fixtures for the release component.

| Reference target | Fresh frame | Approx. track, native px | What to check |
| --- | --- | ---: | --- |
| Magma Imp | 19:06 | 122 × 20 | 1.14M / 2.07M sits beside ×19 and 930K. The adjacent target has its own tally. |
| Dominus Infernus | 20:41.5 | 96 × 13 | The warm boss title and full 203M bar are separate from the orange court lighting. |
| Toxic Scavenger | 35:23.5 | 55 × 10 | Read the rightmost foreground actor's track separately from the adjoining accumulated damage number. Several titles overlap at this distance. |
| Dominus Vespertilio | 26:56 | 59 × 8 | A distant guardian still carries the same two rows against a green gate. Individual glyph edges are uncertain here. |
| Valkyrie | 38:46.5 | 83 × 13 | An alert partly covers the title. The track still carries a value in trillions. |
| Dominus Aureus | 38:29.8 | 51 × 8 | The distant bar sits above the winged headpiece. Use the subsequent encounter reading of 238T to exercise formatting. |

![Native later-world enemy nameplates, target-side hit tally and court timer](../../evidence/enemy-ui-later-and-states.jpg)

**Open source measurement.** To measure the original cutoff behavior, enter one quiet field with an untouched mob and then one cleared, respawned court. Hold zoom and FOV steady. Frame the entire actor with its name and full HP, back straight away until the plate disappears, then walk forward until it reappears. Hold each side of the transition with the same landmark, feet and camera framing visible. A second pass with the avatar stationary and only camera zoom changing distinguishes camera-dependent visibility from character reach. A calibrated distance readout would be needed to claim exact source studs. The owner’s finite cutoff and physical sizing rule already governs our implementation.
