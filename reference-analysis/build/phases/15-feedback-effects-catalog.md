# 15 · Feedback effects catalog: loot, numbers, toasts, motion and sound

[Phase index](README.md) · [Production chapter 07](../production/07-interface-and-feedback.md) · [Pack motion study](../../parity/pack-opening.md) · [Audio evidence](../../11-audio.md) · [VFX authoring](../vfx-authoring.md)

**Deliverable.** Every grant, gain, refusal, milestone and state change a player causes gets the same kind of response it gets in the reference game. This applies to loot on the ground, floating numbers, HUD counters, toasts, guidance, travel, combat, collection and menus. Each response has its visual, motion, UI and sound defined. A tester should be able to mute the game and still read every result, then close their eyes and still hear the important ones.

This chapter merges about 250 raw sightings from all six recordings into **72 catalogued effects** in ten families. Nine parallel sweeps covered Fresh 00:00–40:59, A 00:00–11:48, C, B, Pet and Pet 2. Coarse passes ran at 1–2 s, with 0.1–0.25 s stepping where an effect fired. Each sweep paired visuals with an accent list. An accent is a short sound that rises clearly above the backing music. Two claims were re-stepped in the main session: the rebirth cut and the kill-loot stream. The full pack-opening sequence is already scored beat by beat in the [motion study](../../parity/pack-opening.md). Only what that study does not cover is listed here.

## How to read an entry

- **Reference** gives the recording and clock: **A**, **B**, **C**, **Fresh**, **Pet**, **Pet 2**. The first clock listed is the best one to step through.
- **Sound** gives the accent clock and how far it rises above the backing music, as measured by [`audio_accents.py`](../../../tools/reference_frames/audio_accents.py). "None clear" means the music masks it or nothing fires. Accents in Fresh before about 01:00 follow near-silence and read tens of dB too high. Use them for timing only.
- **Build** names the layer that renders the effect: Niagara bake, Roblox geometry, world billboard, HUD, toast lane or takeover. It also names the existing module to extend where there is one.
- **Status** is **Observed** (seen in a stepped frame), **Coarse** (seen at 1–2 s sampling; timings approximate) or **Open** (needs footage; see [recording requests](#recording-requests)). An **Authored** row is our own proposal and needs the owner's decision.

Reference nouns map to ours as follows: card → pet, holder → pen place, Abilities button → Pets binder button, Cards tab → Pets tab, Fuse/Merge → Evolve. **Match** which events get feedback, the layer each uses, sequence, duration, prominence and where on screen it sits. **Design ourselves** the palette, type, wording, particle art and sound assets, using the [art tokens](../03-interface-and-restyle.md) and the [interface-build rules](../../../.agents/skills/interface-build/SKILL.md). Quoted strings and colours below are evidence of what the reference shows. They are not copy or swatches to reuse.

## Shared feedback language

The reference gives each meaning one colour role across the whole game, so a player can read a result from colour alone. Keep the roles: one hue per meaning, with error, milestone, level and the two currencies all distinct. Assign the hues from our token set. The reference colour is listed only so a reviewer can recognise the role in the footage.

| Meaning | Reference colour and type | Where it appears | Reference |
| --- | --- | --- | --- |
| Cash gained | Green "+$N" with a dark outline. Green banknote bundles with an orange band. | Over the avatar or the pen place. The wallet sits top-left. | A 02:15.2 "+$61", Fresh 21:04 "+$9.33K" |
| Power gained | Purple "+N Power" from kills. Yellow (early: white) "+N" with a magenta eight-point star from training. Magenta star orbs on the ground. | Over the avatar. The Power total sits above the XP bar. | A 02:15.2 "+808 Power", A 00:16 white "+5", Fresh 24:30 yellow "+5.66K" |
| Level | Gold-to-cream gradient "LEVEL N!" with a heavy brown outline and bevel. | Screen space just above the Power total, about 72–83% of picture height. | A 02:15.2, Fresh 01:13.6, 25:50.2 |
| Success / information | White, heavy dark outline, no panel, about 1.2–1.5% of picture height. | Top centre, over the open panel's title bar. | Fresh 16:31 "Equipped your best card!" |
| Refusal / error | Red, dark outline. Each press adds another line about 3% lower. | Top centre. | Fresh 24:27.4 three "Not enough cash!" lines |
| Milestone | Bright green ("The gate is open!", "Ready to rebirth!"). Magenta for a second, rarer unlock ("The Card Shrine is unlocked!"). | Top centre under HP. | Fresh 25:45.8–25:48 |
| Capacity warning | Yellow. | Top centre. | Fresh 21:33.9 |
| Hint / next unlock | Gold-yellow with a green or dark outline. | Top centre. | C 01:16 "Merge 1x more to unlock Axe Kick!" |
| Damage / K.O. | Small white or orange numbers. Red-orange italic "K.O.!" | At the target. | Fresh 01:21.6, A 02:33.7 |

**Rarity colours** run through borders, rings, reveal words, income labels and Index rows. Our tier colours come from the pet catalogue and tokens. The reference order is evidence of the escalation pattern: Common is white or grey. Uncommon is green. Rare is blue or cyan. Epic is purple. Legendary is gold. Mythic is red. God is rainbow (Fresh 28:02.8). Each step up adds layers instead of only recolouring. Legendary adds an orange-gold ring and a golden ray burst behind the card (Fresh 22:13.9, 10:05.6). Mythic tints the whole reveal background red with red rays (Fresh 22:38–22:40). Map these to the pet catalogue's tiers in [the release catalog](../04-release-catalog.md). The current reveal looks in [PackRevealFx](../../../src/client/ui/PackRevealFx.luau) already key on rarity.

**Type.** In the reference, every feedback string is a heavy rounded sans-serif with a thick dark stroke. Use our display face at the same weight and prominence. Over the world, nothing sits on a panel except the zone band and objective pill. Keep live text separate for amount, unit and label so values can tween.

## Runtime structure

These are build proposals. The sequencing rules come from [chapter 07](../production/07-interface-and-feedback.md): the server commits, the client presents, and a presentation never grants twice.

1. **One feedback receipt per committed result.** The server emits a typed receipt for each event: kill reward, chest or pack grant, bank, purchase, refusal, level, unlock, placement, evolution, rebirth, death and claim. The client `FeedbackDirector` fans it out to the layers below. Loot magnetize and counter tweens are presentation of a value that has already been granted. They always settle on the server's latest value, even if a menu opens mid-flight.
2. **Layers, front to back.**
   - **Takeover:** pack reveal.
   - **Modal stack.**
   - **Toast lanes.**
   - **HUD.**
   - **Screen FX:** white teleport wash, darken.
   - **World labels:** stud-sized `BillboardGui` with an explicit `MaxDistance`, following the [world UI distance table](03-ui-work-orders.md#world-ui-distance-and-sizing). Pickups use 36 studs, kill tallies 52 and guardian tallies 70.
   - **World FX:** Niagara-baked emitters, Roblox geometry, trails.
3. **Pools.** Loot pieces, floating numbers, rings and toast lines come from client pools with hard caps. Training spawns a floater every 0.15–0.25 s, and a kill can drop 30 pieces. Coalesce past the cap: merge cash floaters within 0.3 s into one larger value, and keep the newest level label.
4. **Toast lanes (authored improvement).** The reference stacks toasts without a queue, so they overprint each other and the objective pill. For example, the objective card covers the farming confirmation (A 03:42) and other toasts (Fresh 12:22, 28:46). Keep the reference's look, position and hold. Give it three lanes in a fixed vertical order: milestone, information/error and hint. Add a maximum of three lines per lane and a separate band below the objective card. Repeated identical errors refresh the top line with a count, such as "×3", instead of adding lines.
5. **Settings respected.** Fresh 01:57–01:58.5 shows Music, Sound Effects, Camera Shake, Vibration, Others' Trails & Auras and Effects Quality. Reduced quality keeps every stage's silhouette with fewer particles, as the [game-vfx rule](../../../.agents/skills/game-vfx/SKILL.md) requires. Camera Shake off removes shake only. Others' Trails & Auras off hides other players' cosmetic effects but never their combat warnings.
6. **Sound buses.** Use three `SoundGroup`s: Music, UI and World SFX. The backing music is one continuous loop of about 53.43 s across menus and the takeover ([audio](../../11-audio.md)). Never restart it per screen. Rate-limit repeating cues per family. Pickup ticks collapse to at most one every 0.08 s with rising pitch across a streak.

## Catalog

### 1 · Loot, pickups and banking

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| L1 | **Kill loot burst and magnetize.** Ordinary enemy defeated. | A 02:14.0–02:17.2 ([sheet](../../evidence/feedback-loot-stream.jpg)), Fresh 01:14.4–01:16, 08:00.0–08:00.7, A 08:34–08:38 | 15–30 pieces: green bundles (about 0.3 avatar height) and magenta star orbs (about 0.15), with a few purple shards trailing. They arc out radially in about 0.3 s, tumble and rest 0.3–0.8 s, then stream to the avatar over about 0.5 s with white streaks. They vanish on contact. Each arrival steps the wallet: $100 → $116 → $149 → $161 between A 02:14.0 and 02:15.6. Sound: none clear per piece. | Pooled client meshes on physics-free arcs. Niagara **LootSpark** at spawn and **PickupPop** on contact. The magnetize target is the HumanoidRootPart. Grant is already committed at K.O. | Observed |
| L2 | **Field chest / crate burst.** Chest-type target broken. | Fresh 21:01.0–21:04, 11:02.0–11:05, 34:32.6–34:33.0 | A yellow-white pillar reaches the top of the frame at ignition (0.3 s). The lid flies off and tumbles. A fountain of 10–20 green, purple and pink gems arcs out under gravity and lingers. The chest fades over about 1 s, and the gems magnetize over about 1 s. Then "+$9.33K" appears and Power jumps in steps. A multiplier tag sits on the chest, and "Respawns in 1:25" shows over the spot afterwards. Sound: **Fresh 21:01.30 +16.9 dB** at ignition. | Niagara **ChestBeam**, **ChestBurst**. Lid is Roblox geometry with a scripted tumble. | Coarse |
| L3 | **Guardian K.O. chest and pack drop.** Guardian defeated. | A 02:42.8–02:46.5 (stepped at 0.05 s), 09:08–09:12; Fresh 05:54.0–05:59 (0.25 s), 01:29.2–01:34, 15:36.2–15:40, 21:31.0–21:35.0 (0.05–0.1 s), 39:42.6–39:43.5 | "K.O.!" and a yellow ground ring flash. **Drop:** about 0.4 s after the K.O. ring (A 02:42.8 → 02:43.2; Fresh 05:54.3 → 05:54.8) the chest falls from about one chest height in a single frame (airborne A 02:43.1) and lands inside a yellow pillar on a pale disc. It lands squat and whitened (02:43.2), is square again by 02:43.3 and its white tint is gone by 02:43.5, while a pale ground ring spreads to about 1.6 chest widths. A down-arrow bobs over the closed chest. The objective reads "Grab his loot!". **Open (automatic):** the chest has no prompt and opens by itself about 1 s after landing: A 02:43.2 → 02:44.2, Fresh 05:54.8 → 05:55.8, Fresh 21:31.4 → 21:32.3. At Fresh 21:31–21:33 the avatar stands about ten studs away and does nothing, and the chest still cracks, opens and sprays; the loot then streams to the avatar wherever it stands (+$166 → +$996 by 21:35.0). For about 0.35 s before the open a glowing pink seam shows under a barely lifted lid (Fresh 21:31.9–21:32.25; A 02:43.9–02:44.1). At 02:44.2 (Fresh 05:55.8, 21:32.3) it snaps back on a rear hinge to a little past vertical; the chest whitens, a white-gold ring flashes outward at mid height (to about 2.5 chest widths by 02:44.4), a yellow sky beam drops on the chest again and cash and gems fountain out for 1.5–2 s. **Full bag:** a chest still drops at 5/5, opens on the same clock with the beam and the spray, and the "You can't carry any more packs!" toast arrives just after the open (Fresh 21:31.4 → 21:32.3 → 21:33.5; Ruins 21:49.5 → 21:50.0). The lid stays open and the interior glows warm white (02:45.0–02:46.5). *Correction:* the pack card does not hover over the chest. It lands on the ground beside the chest (Fresh 05:56.2, lying tilted a few studs out), rests about 0.75 s even with the avatar next to it, then picks itself up and flies to the avatar in about 0.25 s (05:56.95 → 05:57.2) with no input. "+Hero Pack" pops over the avatar in the pack colour 0.2 s later (05:57.4). In A the card reaches the avatar at 02:45.6–02:45.7 and "+Rookie Pack" pops at 02:45.9, so open → card at the avatar is about 1.4 s in both recordings. At A 09:10.2 the camera closes on the chest. Sound: **Fresh 05:55.05 +24.6 / 05:55.40 +26.9 dB** as the chest appears. | [RewardProps](../../../src/client/feedback/RewardProps.luau) poses local doubles of the court chest: drop 0.12 s from 8 studs, squash 0.16 s, flash 0.3 s, ground ring 5 → 15 studs; [EncounterRewards](../../../src/server/managers/EncounterRewards.luau) opens every chest itself `ChestOpenDelay` = 1.4 s after the K.O. (landing 0.4 s + 1.0 s), full bag included, and has no chest prompt. The coffer mesh is split at runtime into body and lid; from 0.4 s before the expected open the lid rattles up to 7° over a lit pink interior on the case top, then snaps to 118° and rests at 108° with a 0.25 s flash and a mid-height ring. Niagara **BossKOFlash**, **ChestBeam** (landing and again at the open), **ChestOpen**, **PackShimmer** ([Loot](../../../src/client/feedback/Loot.luau), landing at `Loot.ChestDelay` = 0.4 s). Each pack card is a small transparent block carrying the pack wrapper art (`PackTextures.wrapper`) as a SurfaceGui on both faces (110 px/stud, MaxDistance 120, rim in the pack's rarity colour). It is tossed 3–4.5 studs out toward the avatar over 0.35 s, rests 0.75 s leaning back and turning with the **PackShimmer** loop, then flies to its orbit slot (0.25–0.8 s by distance, appears in place beyond 140 studs), and "+<Pack>" pops over the avatar 0.2 s later. Without the EditableMesh API the whole chest pops on open with a lit seam for the crack, and the portal current stays still. Native Play check 28 Nov 2026 with the split live (real-time capture): landing, crack 0.35 s, open at landing + 1.0 s and portal 0.4 s later; six kills in a row on one court, the sixth at 5/5, each opened at landing + 1.01 s, and the full one opened empty with the full-bag notice and the ground orb. | Observed |
| L4 | **Carried pack and carry fraction.** Pack picked up. | A 02:46.0–02:50.2; Fresh 06:08.0–06:12.0 (0.2 s), 21:31–21:35, 21:50 | *Correction:* carried pack cards do not ride on the back; they orbit the avatar. At Fresh 06:08–06:12 two cards (2/5) circle at torso height just outside the arms, on opposite sides, facing outward, so a card at the side is seen edge-on (06:09.6) and one in front shows its full face (06:08.8, 06:10.8). One lap takes about 3.6 s (06:08.0 → 06:11.6). "1/5" hangs overhead. "+Rookie Pack" (white-blue), "+$220" and "+104 Power" pop and fade in about 0.8 s. | Carry billboard, 44 studs. [Loot](../../../src/client/feedback/Loot.luau) orbits one card per carried pack (up to 10) at radius 2.6 studs, 0.15 studs below the root, one lap per 3.6 s, evenly spaced (slots ease to the new spacing when the count changes), front faces out, with a slight bob and tilt. Packs that never came out of a chest here (rejoin, respawn) appear in the orbit directly. | Observed |
| L5 | **Capacity refusal.** Full bag touches another pack. | Fresh 21:33.9, 21:35.1, 21:50.0 | Yellow "You can't carry any more packs! Claim them in a safe zone" holds 3–4 s and re-fires during the burst. The uncollectable pack stays as a spinning blue orb on the ground. Cash and Power still arrive. | Warning lane. The ground orb is a pooled loot piece that stays put. | Coarse |
| L6 | **Bank on arrival.** Avatar reaches home with cargo, either by walking in or by auto-teleport. | Fresh 21:53.2–21:55.0, 27:36.6–27:37.4; A 02:51.8–02:53.0 | Small pack sprites swoosh about 0.5 s from the avatar to the Pets binder button. The red badge increments per arrival (1 → 3 → 5). Yellow-orange "+1 PACK!" / "+3 PACKS!" slides out beside the button and holds about 1 s. A yellow side arrow bobs at the button. Sound: **three hits at Fresh 21:52.75 / 21:53.05 / 21:53.30, +15.5 / +16.0 / +17.9 dB**. | Screen-space tween from the avatar's projected position to the button's `AbsolutePosition`. Badge pop. | Coarse |
| L7 | **Pen income tick.** Pen pet earns. | A 07:06–07:14; Fresh 03:50–06:30, 31:35 | The superpower game shows only a soft white puff at a place every 1–2 s, and the wallet rolls continuously. There is no per-tick floater and no icon flight. The pet reference instead stacks 3–4 "+50" chips rising and fading about once per second (Pet 01:00–01:32). | Pen place puff (Niagara **PenTick**). A chip stack is an **Authored** option that rate-limits to the pen owner's camera range (32 studs). | Coarse |
| L8 | **Pack pickup in the hub.** A free or earned pack is granted outside combat. | Fresh 03:44.0, 39:44.0 | A small pack card flies to the binder button. "+1 PACK!" in yellow with an orange burst, and the badge ticks up. | Same as L6. | Coarse |

### 2 · Floating numbers and labels

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| F1 | **Training tick.** Each station rep. | A 00:15.0–00:18.0; Fresh 00:56.0–01:00, 08:10–09:06, 24:30.1–24:31.9, 31:37–31:40; B 00:00–00:30 | "+N" with a magenta star icon. It is white at Level 1 and yellow from early on, with a thick outline at about 2.5% of picture height. It spawns every 0.15–0.4 s, 6–10 alive at once, in a ring around the avatar at about 25% picture width. Each drifts up and outward and fades at about 1 s. On the first bench (Fresh 00:56) they arc toward the Power total. Size does not grow with value (+5 to +20M). Sound: a possible per-rep tick at 0.25 s (Fresh 00:55.9–00:59.9 and A 00:14.7–00:18.25, +6–9 dB). Weak. | World billboards at 36 studs from the training station, pooled. The arc-to-counter variant is screen space. | Observed |
| F2 | **Kill reward text.** Reward credited. | A 02:15.2, 02:16.8, 02:23.8 ("+$158", "+2.08K Power") | Green "+$N" over the avatar with purple "+N Power" beneath. A new value **replaces** the old one rather than stacking. Rises and fades in about 0.8–1 s. | Avatar billboard, coalescing window 0.3 s. | Observed |
| F3 | **Damage numbers and K.O.** Confirmed hit; defeat. | Fresh 01:21.6, 11:52, 27:12; A 02:33.7 | Small white or orange numbers stack at the target. They are readable at mob range and unreadable in dense fights, which is acceptable. Red-orange italic "K.O.!" rises and pops for about 1 s. | Existing pooled numbers in [EchowingGeometry](../../../src/client/controllers/EchowingGeometry.luau). Cap at 52 / 70 studs. | Coarse |
| F4 | **Streak multiplier.** Successive kills inside the streak window. | A 02:24 ("12x", "+22% MULT"), A 02:14.4–02:17.2 (2x → 6x); Fresh 01:12–01:24 (2x → 14x), 27:12 (72x) | Italic "Nx" above the avatar with a thin red drain bar and a small purple "+N% MULT" caption. Colour ramps from grey-white to orange-red as the count climbs. It pops (about 0.2 s scale punch) on each kill and resets after a few idle seconds. | Avatar billboard. The drain bar reads the server streak deadline. | Observed |
| F5 | **LEVEL N!** XP threshold crossed. | A 00:19.4, 02:15.2, 08:35.0; Fresh 01:12.8–01:24, 14:21.2–14:23.6, 25:50.2–25:50.8, 31:36.5–31:40; B 00:10.2–00:11.4 | Screen-space gold gradient text, 4–8% of picture width, above the Power total. Pop overshoot about 1.3 → 1.0 in 0.2 s, then a 1–1.5 s hold with a slight rise and fade. Chained levels stack or cross-fade (Fresh 01:21.6, 35:31.5). In the pen's rapid training the label updates in place every 0.25 s. A small "LEVEL UP" with trailing ghost copies floats above the head. On early levels an orange ground ring and short vertical pillar flash around the avatar (Fresh 01:14.0–01:14.2, fade 0.4 s). Sound: **A 00:19.50 +18.9 dB** on the first level. No accent on later levels (Fresh 14:21, 31:36, 39:38.2). | HUD label plus Niagara **LevelUpRing** at the feet. Sound: a full sting on the first level of a session and on every 10th level. Otherwise a soft chime rate-limited to one per 0.5 s (**Authored**, from the observed pattern). | Observed |
| F6 | **Upgrade purchase cascade.** Each upgrade rank bought, including held buy. | Fresh 30:45–31:07.5, 36:12–36:20 | One white line per purchase, such as "Crit Chance 10.5%" or "Cash Multiplier x1.3". A new line every 0.15–0.25 s while held. Lines stack upward over the panel title and fade. Sound: possible ticks at Fresh 30:46.10 / 47.50 / 49.45 (+7–9 dB). Weak. | Information lane with the stack limit; refresh text in place after three lines. | Coarse |
| F7 | **Boss respawn plate.** Guardian or chest is waiting to respawn. | Fresh 01:46, 05:18, 14:01, 17:50 ("Noob King / Respawns in 1:24") | A gold crown, the name in orange, "Respawns in M:SS" in white italic, and a thin orange draining bar over the spawn point. | Guardian plate role (95–155 studs). | Observed |

### 3 · HUD reactions

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| H1 | **Wallet step and roll.** Cash credited. | A 02:14.0–02:15.6; Fresh 01:10–01:34, 31:35 | Steps per arriving pickup and rolls smoothly for pen income. There are no icon fly-ins for income. K/M/B/T abbreviations switch in place. | HUD tween in [HudApp](../../../src/client/ui/HudApp.luau). Each step gets a 5–8% scale punch over 0.1 s. Always land on the server value. | Observed |
| H2 | **Power total and XP bar.** Power gained; level crossed. | A 00:19.4; Fresh 14:21.0–14:21.4, 25:50.2; B 00:18.0, 00:22.5 | The bar fills in steps. On a level, the bar wraps with overflow, and the level number, maximum and quick-buy prices all change **in the same frame**. The level star swells about 1.5× for one beat (A 00:19.4). A magenta "+N" tag rides the bar's left edge on gains. The label scales about 10% for 0.1 s. | HUD. | Observed |
| H3 | **Notification badge.** Unopened packs, claimable Index row, gift. | A 02:52.0, 06:19.5–06:44; Fresh 28:04.8, 09:44 | A red circle with a white count at the top-right of the binder button and Index tab. It pops on increment and decrements as packs open. | HUD badge driven by the snapshot count, not by feedback events. | Observed |
| H4 | **Rebirth readiness.** Level approaches the requirement. | Fresh 31:37–31:40 (73% → 100%), 38:04; A 01:22 | A percent label beside the rebirth count climbs. At 100% a green toast "Ready to rebirth! Cash & Power x2" appears and the meter turns green. | HUD plus milestone lane. | Coarse |
| H5 | **Move cooldown.** Move cast. | A 02:44.2–02:46.0 | Slot art darkens with a countdown overlay including tenths (1.0, 0.7, 0.4, 0.1), then recolours at ready. | Existing move row. Add a ready flash (**Authored**: 0.15 s white rim). | Observed |
| H6 | **Avatar HP.** Damage taken; heal; maximum raised. | Fresh 12:06.6–12:09.6, 03:24 (366 → 403 after the free upgrade); A 11:32.7–11:36.0 | The red top bar drops in chunks per hit with exact numerals. There is **no damage flash, vignette or low-HP warning** in any recording. | HUD. A low-HP edge pulse is **Authored**. | Observed |
| H7 | **Buff timers.** Potion used; boost bought. | Fresh 17:44 onward, 07:22–07:38 | Thin coloured chips flank the XP bar ("x1.5 Power" blue, "x1.5 Luck" green, "x1.5 Health" red) with countdowns. Right-rail boost chips swap text instantly (2x → 4x → 8x). | HUD. | Coarse |
| H8 | **Boss bar and intro banner.** Guardian engaged. | Fresh 27:07.6–27:08.4; 15:05, 35:00 | A crown icon and huge gold "Dominus Vespertilio Lv.140" across the lower centre, with HP "109B/109B" and a damage total. It holds about 0.6 s, then collapses into the thin top-centre boss bar. The bar drains with a lag segment. Sound: **Fresh 27:07.90 +16.3 dB** intro sting. | HUD banner tween. Lag segment on the bar. | Coarse |

### 4 · Toasts and banners

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| T1 | **Information toast.** Equip Best, merge, place, auto-place, item added. | Fresh 16:28–16:40, 28:44–28:46, 31:31; A 07:04, 07:10 | White outlined line, top centre, fade in about 0.2 s, hold about 2 s, fade, no rise. Strings include "Equipped your best card!", "Merged 4 cards!", "Best cards placed: 10", "Your best cards are already on your holders!" and "Took Sun King off your base to fight with it". | Information lane. | Observed |
| T2 | **Refusal toast.** Short cash, too few copies, nothing to merge, under the level requirement. | Fresh 24:27.4–24:28.2, 31:45, 08:46; A 02:04, 08:16–08:20; B 00:13.5; C 01:48 | Red line, roughly 1.5–2 s hold. Each repeat adds a line about 3% lower, up to three. The red text states the requirement and price: "Not enough cash! The upgrade costs $162K", "Need 5 copies to fuse", "You need Level 40 to rebirth". Sound: candidate error blips at A 08:18.25–08:21.80 (+13–14 dB), not confirmed. | Information lane, red style, ×N refresh. Pair with a soft low blip (**Authored**). | Observed |
| T3 | **Milestone toast.** Gate opened, shrine unlocked, rebirth ready. | Fresh 25:45.8–25:48, 05:54, 11:36, 36:50; A 10:16 | "The gate is open!" in green, with "The Card Shrine is unlocked!" in magenta beneath. Holds about 2.2 s. A golden glow and light column stand at the guardian's corpse. Sound: Fresh 25:44.85 +15.4 dB. | Milestone lane. Niagara **GateOpenPulse** on the forward gate's runes. | Observed |
| T4 | **Unlock toast.** Trail, aura, potion or Index row granted. | Fresh 10:40, 10:52, 17:30, 24:10, 24:20, 22:53.4–22:57; A 04:02, 04:11 | "Glow Aura unlocked! x1.5 Power & HP", "Lime Trail unlocked! +15 Speed", "Power Potion I added to Items!" and "Rare complete! +10% Cash & Power forever + 1 Champion Pack" (holds about 4 s). The stat line in the open shop updates in the same frame, for example "Walk Speed: 45 (+15 from Lime Trail)". Sound: **Fresh 24:08.55–24:09.10 (+13.3 / +17.2 / +15.6 dB)** on an aura unlock; **A 04:02.25 +15.8 dB** on a trail unlock. | Milestone lane plus the cosmetic's own world effect (W4). | Observed |
| T5 | **Hint toast.** A merge or evolution is close. | C 01:16, 02:04, 02:40; Fresh 29:08–29:20 | Gold-yellow "Merge 2x more to unlock Corona! Merge 4x more to unlock Eclipse!", held several seconds. | Hint lane, only while idle in the world. | Coarse |
| T6 | **Purchase thank-you.** Paid boost fulfilled. | Fresh 07:22, 07:30, 07:38 | Green-white "Power boost is now 2x!" with white "Thanks for supporting our game!" beneath, holding 3–4 s. The rail chip swaps at once. | Milestone lane, from the receipt only (see [chapter 09](../production/09-commerce-social-and-return.md)). | Coarse |
| T7 | **Zone title.** Crossing into a region. | Fresh 01:42, 05:22, 14:04–14:06, 21:30, 34:28–34:58, 39:39.5–39:40.0; A 05:16, 08:30–10:22 | The bold outlined region name sits at about 25–35% picture height. Some views have a soft dark band (A 08:30). It is coloured per biome: The Forest green, Frozen Peaks light blue, The Volcano red-orange. The name **types in letter by letter** ("Toxic" at 39:39.5 → "Toxic Wasteland" by 39:39.9), holds 2–3 s and fades. The Ruins adds a red "!!" icon (A 08:30). Sound: a possible stinger at Fresh 14:05.55 (+16.7 dB). Low confidence. | HUD layer, with a letter-reveal tween at about 25 characters/s. | Observed |

### 5 · Guidance

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| G1 | **Objective card.** A step begins or completes. | A 00:07, 02:51.4, 03:42.2; Fresh 00:56–01:02 | A purple pill under HP with an imperative line, an optional white subline ("Click to punch · Press E, F for powers!") and a thin progress strip. On completion the strip fills green and a check appears. The text swaps about 0.4 s later. | Existing tutorial HUD. Add a 0.15 s scale punch on completion (**Authored**). | Observed |
| G2 | **Ground chevron route.** Active objective with a world target. | Fresh 00:50, 01:02–01:10, 03:02–03:08; A 00:07, 02:42–02:52 | Black-edged yellow chevrons march toward the target on a 0.5–1 s loop. They become a dashed line at range and fade near the target. A yellow edge arrow points at an off-screen target (Fresh 03:04, A 02:24). | Beam or decal strip with scrolling texture. The edge arrow is HUD navigation ([HudPointer](../../../src/client/ui/HudPointer.luau)). | Observed |
| G3 | **Bobbing target arrow.** World target or HUD control is next. | Fresh 01:22, 02:02, 03:20–03:22; A 02:52–02:58, 03:19–03:20 | A yellow down-arrow bobs over a world target. A side arrow bobs about 10 px at about 1 Hz beside a HUD button or menu control (FREE, Equip Best). No spotlight or full-screen darken appears in Fresh. A 02:52–02:58 darkens the play area to isolate a tile. | HudPointer. The darken is a modal-stack scrim. | Observed |
| G4 | **Locked feature.** Interact before the unlock. | Fresh 07:12 | A small dark panel with a padlock: "Beat Dominus Inferno to unlock the shrine". | Modal. | Coarse |

### 6 · Combat and death

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| C1 | **Enemy hit react.** Confirmed hit. | Fresh 01:21.6; A 02:16.2, 02:33.0 | The target glows yellow-orange or flashes red for about 0.1 s. Small orange puffs appear. A heavy hit knocks a mob airborne (Fresh 14:10–14:20). The mob ragdolls on K.O. | Highlight flash in [EnemyAnimator](../../../src/client/controllers/EnemyAnimator.luau). Niagara **HitSpark**. | Coarse |
| C2 | **Aggro alert.** A mob notices the avatar. | Fresh 01:23–01:24, 13:12; A 02:16 | A red "!" pops above the mob. | Enemy plate ([EnemyPlates](../../../src/client/controllers/EnemyPlates.luau)). | Observed |
| C3 | **Ground warnings.** Mob or guardian wind-up. | Fresh 05:34–05:50, 12:02–12:09, 15:05–15:33, 25:26, 39:20–39:28; A 02:40–02:42, 11:32.3–11:35.3 | Translucent red or pink discs (4–6 avatar widths) and lanes, with yellow lanes for a different attack. They grow and strengthen over about 1–1.5 s, then flash off at release with a white or icy burst. Several can overlap. | Already specified in the [enemy runtime contract](12-enemy-runtime-contract.md) and [move sheets](11-mob-and-boss-abilities.md). Listed here for completeness. | Observed |
| C4 | **Impact rings and floor prints.** Pet or avatar area hit. | Fresh 19:04, 19:32, 20:25.5, 35:04; A 08:30, 09:24 | Concentric white rings and radial spark lines (50–60% picture width at peak), a jagged white floor starburst and spike crowns. They expand over about 0.5 s and fade by about 1 s. | Belongs to each move's Niagara system ([game-vfx](../../../.agents/skills/game-vfx/SKILL.md)). | Coarse |
| C5 | **Signature burst.** A pet's biggest move connects with a cluster. | Fresh 25:57.4–25:59.0 | A white-yellow flash sphere (0.2 s), a golden lightning star and a frame-height light pillar (peak 0.4 s), orange fire with dark smoke, then a lingering green cloud. Smoke fades over about 1.2 s. Sound: Fresh 25:56.95 +18.6 dB at the cast. | Move-specific. Use as the intensity benchmark. | Coarse |
| C6 | **Avatar death and pack loss.** HP reaches 0 with cargo. | Fresh 12:06.6–12:14; A 11:32.7–11:44 | HP falls in chunks to 0. The avatar turns pale inside a white ring burst and disappears. Red "You died and lost 3 packs!" appears top centre, with a small red "LOST". There is **no full-screen red flash**, and the HUD stays up. The **RECOVER PACKS?** modal drops from the top. It shows pack art with an ×3 badge, a green draining countdown (8 → 0, about one unit per second), a gem button, a red No and a "2x Damage" sub-offer. It survives the respawn at home, where HP refills instantly and a HOME marker shows, then closes at 0. Sound: added signal at A 11:36.0 that the analysis cannot split into its parts. | Niagara **DeathBurst**. Recovery modal per [chapter 07](../production/07-interface-and-feedback.md). | Observed |

### 7 · Travel, world and character state

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| W1 | **Home portal and teleport whiteout.** Chest opened; enter the return portal; capacity auto-return. | A 02:44.6–02:45.0 (appearance), 02:47.0–02:51.3 (entry, stepped at 0.1 s); Fresh 05:56.2, 06:25.5–06:27.1 (0.05 s), 13:21.5–13:22.5, 21:32.7, 21:52.6–21:53.0, 27:36.0–27:36.2, 39:42.6–39:43.5 | **Appearance:** the portal is not in the court until the chest has opened itself, which it always does (L3), full bag included (Fresh 21:32.7, 21:51.5). About 0.4 s after the lid snaps (A 02:44.2 → 02:44.6; Fresh 05:55.8 → 05:56.2, 21:32.3 → 21:32.7) a white streak leaves the chest, the portal grows from its base to full size within about 0.15 s, overbright, and settles to its normal colours by 02:45.0. The objective changes to "Take the portal home" and the down-arrow moves from the chest to the portal. **Idle:** an upright ring on a pedestal with a cream and mint segmented frame that does not turn and a blue swirl inside that does, with a bouncing arrow over the roof. **Entry:** the "Home Portal / Teleport Home" prompt only shows with the avatar at the portal's base: at Fresh 05:58.5–06:26.2 the avatar waits a few studs in front of it for 27 s with no prompt, which fades in at 06:26.4 as it steps in. Prompt-to-wash is 0.6 s there, 0.4 s at 39:42.8 → 39:43.2 and 1.1 s at A 02:49.9 → 02:51.0, and the key badge never shows a hold ring, so the press is a tap (inferred from the varying gap). The avatar stands unchanged at the portal until the wash. *Correction:* the earlier reading that the avatar shrinks into a glowing sphere at 02:50.0 does not hold at 0.1 s steps; the pale shape was the portal's base in front of the avatar. At 02:51.0 the whole frame, HUD included, washes about 85% white, holds briefly and clears over about 0.3 s on the home plot. There is no travel animation. Sound: **A 02:51.15 / .40 / .80 at +26.7 / +27.3 / +26.9 dB**, the strongest pairing in A. | [RewardProps](../../../src/client/feedback/RewardProps.luau): portal double waits for `ChestPendingZones` to clear (server holds the beacon prompt until then), streak 0.12 s, grow 0.13 s to 108% and 0.08 s to 100%, flash 0.3 s, ring at the base; the beacon mesh is split at runtime so its two vortex faces turn at 1.8 rad/s while the frame stays still. [World](../../../src/client/feedback/World.luau) starts Niagara **PortalSwirl** (loop) and the arrow once the portal has grown in, and plays **TeleportCore** at departure without changing the avatar. White wash in the Screen FX layer (reduced effects: 50% white). The return prompt is a tap (`BeaconHold` = 0) and stays disabled until the portal has grown in (`PortalShown`); the server refuses a return while the court's chest is still sealed. Play check 28 Nov 2026: one E tap at 4.5 studs teleported home and banked five packs. Our reach stays 8 studs (proposal); the reference prompt range looks shorter but its portal is smaller than ours. | Observed |
| W2 | **Forward gate.** Gate unlocked; passing through. | Fresh 01:30–01:44, 34:31–34:34, 39:39.0 | Stone pillars with pale-green glowing runes and digits, and a green-white swirl in the arch that pulses slowly. The biome changes in a hard cut at the threshold. | Niagara **GateRunes** loop. World art per [world review](01-world-review.md). | Coarse |
| W3 | **Training station response.** Rep; dismount. | A 00:16, 07:16–07:26; Fresh 00:56 | A white glow at the equipment. "Lifting! Jump to get up" shows top centre. A large white shockwave with radial streaks (about 50% picture width) fires at A 07:24, likely on dismount. Sound: A 07:22.20 +10.9 dB. | Niagara **RepPuff**, **DismountShock**. | Coarse |
| W4 | **Trail and aura.** Equipped; moving. | A 04:03, 04:11, 05:36; Fresh 03:50–03:58, 17:20–17:24, 29:20–30:22, 34:29 | A trail is a tapered ribbon of 2–3 avatar lengths with a lighter core. Its colour follows the trail (white, lime, cyan), and it fades about 0.3 s behind, longer at speed. An aura is a pale halo with sparkles and a glow disc at the feet. Higher tiers add a gold radial starburst about 1.5× avatar height (Lightning, Fresh 34:29). Combined effects can hide the avatar outline (A 05:36), which the reference chapter flags as a readability risk. | Roblox `Trail` with a Niagara-baked texture. Aura uses a Niagara **AuraHalo** loop. Obey the Others' Trails & Auras toggle. | Observed |
| W5 | **Vendor stall presence.** Always; approach. | Fresh 07:44, 10:40–10:50; A 07:40–08:00 | A coloured ground ring (cyan Aura, magenta Potions) pulses slowly under each striped stall. A floating title, plus "LIMITED! 407/1499 LEFT" or "Sold out!" signs. The panel opens on entering the ring and closes on leaving it. | Niagara **VendorRing** loop. Signs follow the world UI table (title 120, ring 55). | Coarse |
| W6 | **Rebirth.** Rebirth confirmed. | Fresh 31:26.6–31:28.2 ([sheet](../../evidence/feedback-rebirth-cut.jpg)) | **The reference is a hard cut.** The panel is up at 31:27.0. By 31:27.2 the HUD reads Level 1, 0/100 and 0 Power, quick-buy resets to +15K, and the avatar is back at the pen. No flash, burst, banner or shake appears in 0.2 s steps. The rebirth count increments. Sound: **31:27.55 +13.8 dB**, about 0.35 s after the cut. | **Authored proposal for owner decision:** 0.2 s white wash, Niagara **RebirthBurst** at the avatar (rising rings, multiplier glyph), milestone toast "Rebirth 2 · Cash & Power x2", and the Power total counting down to 0 over 0.4 s. The server reset is unchanged. | Observed |
| W7 | **Pen pet idle.** Pet resident. | Fresh 29:22, 31:34; A 03:42 | The resident bobs with about 2% amplitude on a period of about 1.5 s above its place. The rarity label is coloured, with a green "+$N/s" beneath at fixed size. | Pet idle animation ([PetController](../../../src/client/controllers/PetController.luau)). Label at 32 studs. | Coarse |

### 8 · Packs, pen and collection

The tear, flip and collect timing lives in the [pack motion study](../../parity/pack-opening.md) and [PackReveal](../../../src/client/ui/PackReveal.luau). This section adds what the sweeps found across many more openings.

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| P1 | **Black bumper.** Open pressed; opening finished; between lots. | Fresh 21:58.0, 28:06, 29:29, 29:38, 40:12 | Full black for 0.3–1.5 s, sometimes with a single white speck, before and after the takeover. | Keep under 0.3 s (**Authored**). The source length varies and is probably load time. | Coarse |
| P2 | **Pack arrival.** Takeover opens. | Fresh 29:29.2–29:30.0, 00:34.0–00:34.8, 16:12 | The pack tumbles in small, overshoots to about 1.15× at 29:29.8 and settles at 29:30.0. The first pack spins in from edge-on and blooms white (Fresh 00:34.5). The banner swings in about 0.3 s after landing, then the pack idles with a sway. Sound: **Fresh 29:29.40 +13.8, 16:01.30 +22.8, 16:13.25 +20.9 dB**. | PackRevealMotion. | Observed |
| P3 | **Rip and deal sound anchors.** Tear completes; backs deal. | Fresh 29:30.60 (+25.0), 39:50.75 (+19.2), 22:08.80 (+19.6); A 03:03.35 (+28.1), 06:12.90 (+18.6); Fresh 28:00.10 / .45 / .80 / 28:01.05 (one tick per card) | One strong foil cue at release, then one light tick per back dealt, about 0.15–0.35 s apart. | Pack sounds via [install_pack_sounds.py](../../../tools/install_pack_sounds.py). | Observed |
| P4 | **Rarity escalation on reveal.** A face turns. | Fresh 22:03.5–22:40, 28:02.0–28:04.0, 10:05.0–10:07; A 06:17.5–06:18.5 | A rarity-colour ring expands to about 1.5–2× the card in about 0.3 s with white star sparks. The rarity word ("RARE!", "EPIC!", "GOD!") is drawn letter by letter on a sine wave, orbiting or arcing over the card for about 0.5–1.5 s, with ghost copies. Legendary adds the gold ray burst. Mythic tints the whole background red. A tilted red "NEW!" tag marks first copies. Sound: **Fresh 23:11.90 +25.0 dB** (Legendary flip, loudest in its window), 28:02.45 +15.4 and A 06:18.00 +13.9 (Rare). Common flips are quiet. | Niagara **RarityRing** per tier and **LegendaryRays**. The Mythic tint is takeover UI. The flip cue's intensity scales with tier. | Observed |
| P5 | **Collect flight.** Collect pressed. | Fresh 28:04.2–28:05.0, 00:48.0; A 06:19.5–06:22 | The faces shrink and fly to the binder button in about 0.6 s under a cross-fade. The badge updates and the Packs tab refreshes with one fewer pack. Sound: Fresh 00:47.95–00:48.60 cluster; Fresh 28:03.20 +7.8 when Collect appears. | PackReveal exit. | Coarse |
| P6 | **Quantity prompt.** Choose a stacked pack. | Fresh 29:28.0–29:28.5, 21:57.5; A 06:08 | "Hey!" dialog: "How many Fighter Packs would you like to open?", with pack art and Open 1 / Open 2. It scales from about 70% to full in about 0.2 s, and the panel behind dims. | Modal stack. | Observed |
| P7 | **Pen placement.** Pet chosen for a place. | A 03:41.4–03:42.4; C 00:15.0–00:18.0; Fresh 16:37–16:46 | The green "Holder N" picker pops from small to full in about 0.3 s. On pick it shrinks and fades in about 0.3 s. The pet rises onto the pedestal and starts its bob. The coloured rarity and "+$N/s" label appears, and "Puncher is farming cash!" shows top centre. The objective turns green. Sound: **A 03:41.95 +25.1 dB / 03:42.20 +15.7 dB**, a strong placement thunk. | Niagara **PlacementLand** (floor ring and upward motes). Pet tween. Information lane. | Observed |
| P8 | **Equip Best auto-place.** Equip Best with free places. | Fresh 24:00, 21:53.3–21:53.6 | Small tilted cards with a glow and a thin streak fly about 0.4 s to each pedestal, and labels appear on landing. Toast "Best cards placed: N". | Same as P7, staggered 0.06 s per place. | Coarse |
| P9 | **Fusion / evolution.** Fuse with enough copies. | C 00:58.4–01:00.4 | "Fused! Level 2!" appears in white top centre at 00:58.8, holds about 1.6 s and fades about 1 s. The tile changes in place (Lvl 1 ×6 → Lvl 2 ×2, Fuse 5/5 → 2/5, +$5 → +$8/s) and the grid reorders. There is **no particle or flash**. Sound: **C 00:58.65 / 00:58.90 / 00:59.15 at +13.1 / +14.5 / +13.5 dB**, a triple confirm. | Keep the triple cue and in-place update. **Authored:** our evolution changes the model, so add Niagara **EvolveBurst** on the tile and on the pen pet, plus a 0.4 s portrait swap. | Observed |
| P10 | **Merge.** Merge or Merge All succeeds. | Fresh 29:50.0–29:54.0, 16:28 | The tile blinks grey for about 0.3 s, then refills with new art and rarity. Toast "Merged N cards!". | Binder tile. | Coarse |
| P11 | **Index row completion.** Rarity row filled and claimed. | Fresh 22:53.4–22:57, 09:54–09:56, 28:36–28:40 | The row border glows gold. A gold CLAIM! button appears. The toast names the permanent bonus and wrapper, "+1 PACK!" shows at the Packs tab, and the header bonus rises (+30% → +45%). | Index view plus milestone lane. | Coarse |
| P12 | **Removed for combat.** Equipping a pen resident. | C 00:40, 03:00; A 08:14.6; Fresh 31:31 | "Took Slugger off your base to fight with it". The pen rate falls in the same frame ($109/s → $71/s at A 08:14). | Information lane. | Observed |

### 9 · Menus, rewards and shops

| ID | Effect and trigger | Reference | What the player sees and hears | Build | Status |
| --- | --- | --- | --- | --- | --- |
| M1 | **Panel open and close.** Any HUD destination or vendor ring. | Fresh 31:40.2–31:40.5, 16:10–16:11, 32:42.5; A 03:41.8 | The panel scales from about 0.85 to 1.0 with a fade in about 0.25 s and a very small overshoot. A dark empty body shows first, and contents fill about 0.2–0.4 s later. Close is the reverse, through a squashed title-strip frame. A 00:49–04:24 dims the world about 40%. Fresh 07:46 shop views do not dim. Sound: none clear. | [MenuKit](../../../src/client/ui/MenuKit.luau). Render contents on the first frame, which beats the reference's empty-body flash (**Authored**). The dim rule is Open. | Coarse |
| M2 | **Tab switch.** Tab pressed. | Fresh 16:46.5–17:09, 33:20–33:27.5 | Content swaps in place. The active pill brightens. Worlds reskins its right pane to the tab's colour in about 0.2 s. Sound: possible clicks at Fresh 16:49.50, 16:52.50, 16:58.20, 17:06.95 (+12–13 dB). Weak. | MenuKit. A soft UI click on the UI bus. | Coarse |
| M3 | **Daily claim.** Claim Day N. | A 04:12.4–04:14.2; Fresh 03:38.0–03:46 | The tile darkens with a green check. The button turns purple ("Claim now!" with the next-reward timer). "Day 1 claimed! +1 Hero Pack!" shows above the panel. A reward card arcs about 0.5 s from the tile to the binder button, then "+1 PACK!" and the badge appear about 0.8 s after the claim. Sound: **A 04:13.45 +15.2 / 04:13.70 +20.5 dB** (chime, then fly sweep); the [audio chapter](../../11-audio.md) measures about 11 dB at 04:13.5. | Reward panel plus L6 flight. One claim cue per receipt. | Observed |
| M4 | **Free claim highlight.** Free upgrade, trail or aura available. | Fresh 03:20–03:36; A 03:46–03:50 | A glowing orange or gold FREE button with a bobbing arrow. After the claim, HP or speed changes immediately and an unlock toast fires. Sound: **A 03:47.45 +23.5 dB**. | Shop row. | Coarse |
| M5 | **Upgrade row purchase.** Rank bought. | Fresh 30:42.5–31:05, 34:22 | Level, effect and price update in place with **no burst** on the row. F6 lines rise above. | Add a 0.12 s row flash and price punch (**Authored**). | Coarse |
| M6 | **Native purchase dim.** Robux prompt. | Fresh 07:16–07:30, 24:28.0; B 00:09.0–00:10.2; C 01:36–01:44 | The game darkens to about 85–90% black behind the platform dialog, with a white spinner and sunburst. On completion a white ring with rays flashes and dissolves in about 0.4 s (B 00:10.2). | Platform-owned. Only the completion flash and T6 are ours. | Coarse |
| M7 | **Empty state.** No packs or items. | Fresh 28:34, 06:44 | "No packs yet! Beat bosses or check the Shop!" with a green Buy! button. | Binder. | Observed |

### 10 · Companion-game ideas (Pet, Pet 2: a different game)

These come from the pet references. They are not parity requirements. They show companion-specific feedback the superpower game does not have. Treat each one as an **Authored** option.

| ID | Idea | Reference | Notes |
| --- | --- | --- | --- |
| X1 | Boss death as ghost → light column → flash → swirl pillar, with a world-space "BOSS RETURNS IN 0:28" counting down on the arena ring | Pet 00:42.0–00:46.0 | A richer guardian K.O. than L3. It could follow the K.O. flash on a first clear only. |
| X2 | Companion capture comet: target burst, ring halo, then a tapering green comet with sparkle dust that flies to the pet | Pet 2 01:53.5–01:57.0 | Model for pet-side reward pickup or evolution travel. |
| X3 | Pen income chip stacks ("+50" ×3–4 rising each second) and a camp total | Pet 01:00–01:32; Pet 2 00:00 | Alternative for L7. |
| X4 | Rare-spawn banner pill with creature icon and rarity word | Pet 2 00:40–00:50 | Future event or limited spawns. |
| X5 | Companion follow bob offset left and right | Pet 00:00–00:08 | Already in pet locomotion. |
| X6 | Offline earnings heap with large yellow total | Pet 2 00:15 | Pairs with [exit and offline income](../../13-exit-and-offline-income.md). |

## Sound cue sheet

Use original sound assets. The anchors below give timing and relative weight from the capture mix. They do not give the source files. The rise column is dB above the estimated backing music at that instant.

| Cue | Trigger | Anchor (rise) | Bus | Weight and notes |
| --- | --- | --- | --- | --- |
| Portal whoosh | Teleport home (W1) | A 02:51.15–02:51.80 (+26.7 to +27.3, three peaks) | World SFX | Heaviest travel cue. Swell in, impact on the white wash, tail on arrival. |
| Pack rip | Tear completes (P3) | A 03:03.35 (+28.1), Fresh 29:30.60 (+25.0) | UI | Heaviest UI cue. One per tear. |
| Placement thunk | Pet lands on place (P7) | A 03:41.95 (+25.1), 03:42.20 (+15.7) | World SFX | Weighty landing plus a light sparkle. |
| Chest reveal | Guardian chest appears (L3) | Fresh 05:55.05 (+24.6), 05:55.40 (+26.9) | World SFX | Two-part: drop, then shimmer. |
| Legendary flip | Top-tier face turns (P4) | Fresh 23:11.90 (+25.0) | UI | Scale the flip cue by tier. Common is near silent. |
| Free claim | FREE pressed (M4) | A 03:47.45 (+23.5) | UI | Same family as the daily claim. |
| Pack arrival | Takeover pack lands (P2) | Fresh 16:01.30 (+22.8), 16:13.25 (+20.9) | UI | Whoosh plus soft impact. |
| Daily claim | Claim receipt (M3) | A 04:13.45 (+15.2) then 04:13.70 (+20.5) | UI | Chime, then a fly sweep with the card. |
| First level-up | First level of session (F5) | A 00:19.50 (+18.9) | UI | Later levels have no accent. Use a rate-limited soft chime. |
| Signature cast | Pet ultimate (C5) | Fresh 25:56.95 (+18.6) | World SFX | Belongs to the move's own audio ([EchowingAudio](../../../src/client/controllers/EchowingAudio.luau)). |
| Bank arrivals | Packs reach the button (L6) | Fresh 21:52.75 / 21:53.05 / 21:53.30 (+15.5 / +16.0 / +17.9) | UI | One tick per pack, rising pitch. |
| Aura unlock | Aura granted (T4) | Fresh 24:08.80 (+17.2) | UI | Bright shimmer. |
| Chest ignition | Field chest broken (L2) | Fresh 21:01.30 (+16.9) | World SFX | Beam crack. |
| Boss intro | Guardian engaged (H8) | Fresh 27:07.90 (+16.3) | World SFX | Short brass-like sting (original). |
| Trail unlock | Trail granted (T4) | A 04:02.25 (+15.8) | UI | Whoosh. |
| Gate open | Gate unlock (T3) | Fresh 25:44.85 (+15.4) | World SFX | Low rumble plus chime. |
| Fusion confirm | Fuse success (P9) | C 00:58.65 / 00:58.90 / 00:59.15 (+13.1 / +14.5 / +13.5) | UI | Triple ascending confirm. |
| Rebirth | Rebirth confirmed (W6) | Fresh 31:27.55 (+13.8) | UI | Pair with the authored burst. |
| Card deal | Each back dealt (P3) | Fresh 28:00.10–28:01.05 (+9 to +12) | UI | Light card ticks. |
| Pickup tick | Loot reaches avatar (L1) | None clear (masked) | World SFX | **Authored.** Soft, coalesced, pitch rises across a streak. |
| Training rep | Each rep (F1) | Possible 0.25 s train, +6 to +9 | World SFX | Low confidence. Quiet tick, optional. |
| Error blip | Refusal (T2) | Candidate A 08:18.25–08:21.80 (+13 to +14) | UI | Unconfirmed against music. |
| UI click | Tab, button | Candidate Fresh 16:49.50 etc. (+12 to +13) | UI | Weak. |
| Zone stinger | Region title (T7) | Candidate Fresh 14:05.55 (+16.7) | Music | Only one title lines up. Open. |

Mute test: run L1, F5, T2, L6 and C6 with sound off and confirm each result reads from the picture alone. Then run them with the music off and confirm no cue is missing or doubled.

## Niagara systems to author

Every standalone effect below is authored in Niagara under `/Game/FeedbackVFX/<Family>/`, baked and played through the existing [VfxPlayer](../../../src/client/controllers/VfxPlayer.luau) pools, per the [VFX authoring chapter](../vfx-authoring.md). Screen-space bakes play as sprite sheets on `ImageLabel` with `ImageRectOffset`. World bakes play on `ParticleEmitter` flipbooks. A placeholder Roblox emitter can hold timing until the bake lands. The effect stays **Open** until the Niagara output plays in Studio. Loot pieces, the pack mesh, the chest lid and trails are Roblox geometry that carry a Niagara layer, under the owner's geometry-plus-Niagara rule.

| System | Used by | Stages to author |
| --- | --- | --- |
| `Loot/LootSpark`, `Loot/PickupPop` | L1, L2, L3 | Spawn flash and motes. Contact pop with a small ring. |
| `Loot/ChestBeam`, `Loot/ChestBurst`, `Loot/ChestOpen`, `Loot/PackShimmer` | L2, L3 | Beam ignition → hold → thin. Lid crack flash → gem fountain → floor sparkle. Looping shimmer on the pack icon. |
| `Loot/PenTick` | L7 | Small rising puff and coin glint. |
| `Progress/LevelUpRing` | F5 | Ground ring → short pillar → motes, 0.4–0.6 s. |
| `Progress/RebirthBurst` | W6 (Authored) | Compression → white flash → rising rings → lingering glyph. |
| `Travel/PortalSwirl`, `Travel/TeleportCore` | W1 | Loop swirl. Shrink-to-sphere core and a burst at the white wash. |
| `Travel/GateRunes`, `Travel/GateOpenPulse` | W2, T3 | Rune loop. One-shot pulse up the pillars on unlock. |
| `Station/RepPuff`, `Station/DismountShock` | W3 | Rep glint. Radial shock with streaks. |
| `Cosmetic/AuraHalo_<tier>`, `Cosmetic/Trail_<id>` texture | W4 | Loop halo, starburst for higher tiers. Trail ribbon texture. |
| `World/VendorRing` | W5 | Slow pulse ring. |
| `Collection/RarityRing_<tier>`, `Collection/LegendaryRays` | P4 | Ring expand with sparks per tier. Ray burst behind Legendary and above. |
| `Collection/PlacementLand`, `Collection/EvolveBurst` | P7, P8, P9 | Floor ring and rising motes. Evolution compression → flash → new-form reveal. |
| `Combat/BossKOFlash`, `Combat/HitSpark`, `Combat/DeathBurst` | L3, C1, C6 | K.O. ring flash. Hit spark. Pale ring burst on avatar death. |

## Owner decisions (authored deviations)

| Topic | Reference | Proposal |
| --- | --- | --- |
| Rebirth moment | Hard cut with a late accent (W6). | Add the RebirthBurst, white wash, toast and Power count-down. The reset rule is unchanged. |
| Low HP | No warning of any kind (H6). | Red screen-edge pulse below 25% HP, disabled with reduced effects. |
| Toast overlap | Lines overprint each other and the objective card. | Three lanes with ×N refresh (Runtime structure, item 4). |
| Evolution | Text plus an in-place tile change, no particles (P9). | EvolveBurst on the tile and pen pet, with a portrait swap. Evolution is our pets' signature moment. |
| Pickup and income sound | Masked or absent. | Coalesced pickup ticks. Optional pen chip stacks (X3). |
| Menu empty-body flash | Body shows empty for about 0.2–0.4 s before contents (M1). | Render contents on the first frame. |

## Recording requests

These would settle the open rows. Per the [project instruction](../../../AGENTS.md), each request gives the starting state, the actions and what to compare.

1. **Isolated sound effects.** Start on a fresh or existing save at home. In Settings set **Music OFF** and **Sound Effects ON** (both toggles exist at Fresh 01:57). Record at 60 fps with game audio only. In order:
   - Ten bench reps.
   - Kill one mob and collect all its loot.
   - Defeat one guardian and grab the chest.
   - Take the portal home.
   - Open one pack, including a flip and Collect.
   - Place a card on a holder, then press Fuse with too few copies.
   - Buy one upgrade, then click an unaffordable one three times.
   - Claim any free or daily reward.
   - Rebirth if eligible.
   - Die once with cargo.

   This replaces every candidate in the cue sheet with an isolated cue and settles F1, T2, M2, T7 and L1 sound.
2. **Move unlock and paid level.** From a card one merge short of an unlock, merge it, then buy one paid level. Compare the toast, slot art and move row before and after. Neither result is in C.
3. **Rebirth at close range.** With the camera close behind the avatar, rebirth once. Record 0.5 s before and 2 s after, to confirm W6 has no effect hidden by the wide camera.
4. **Menu motion at 60 fps.** Open and close Abilities, Upgrades and Worlds three times each. This resolves M1 easing, the dim rule and the empty-body frames.
5. **Phone.** Repeat items 1 and 4 on a phone in landscape so the toast lanes and floating-text sizes can be checked at that viewport.

## Build order and acceptance

1. **Foundation.** FeedbackDirector, receipt types, colour and type tokens, toast lanes, pools, buses, settings hooks.
2. **First trip.** F1, H1, H2, F5, L1, F2, F4, F3, G1–G3, L3, L4, W1, L6, H3, P7, M3. This is the Fresh 00:49–05:59 path. Reproduce it on the G1 review route ([gameplay review](07-gameplay-review.md)).
3. **Depth.** L2, L5, T1–T7, C1–C6, H4–H8, W2–W5, P1–P12, M1–M7, F6, F7.
4. **Sound pass** on the cue sheet, then the mute test.
5. **Niagara bakes** replace placeholders family by family.
6. **Owner decisions** applied as decided.

For each row, pair the first listed reference clock with a native Studio Play capture at comparable avatar scale, camera, state and occupancy. Step both at 0.1 s through spawn, peak and exit, then check the same moment with reduced effects. Check world-anchored rows at two camera distances and across their cutoff. Record the result next to the row ID in the phase's review log. Leave approval to the owner.

## Review log

**First native pass: 2026-11-28.**

- **Setup.** Cloud place 80629123213061, Studio Play, a fresh profile each run, 1920×724 viewport. The runtime is described in [15a](15a-feedback-runtime.md).
- **Evidence.** Reference frames are in `D:\Roblox\SuperheroPets\ref\feedback\<ROW>.jpg`. Native captures are in `D:\Roblox\SuperheroPets\feedback\captures\`. The pairs kept in the repository are listed in the [evidence README](../../evidence/README.md).
- **Statuses:**
  - **Done:** the native capture matches the reference on layer, position, prominence and sequence.
  - **Placeholder-awaiting-Niagara:** the row works, but its Niagara system still plays a Roblox placeholder emitter with `NiagaraBake = "blocked"`.
  - **Open:** not yet verified.
  - **Flagged-for-owner:** an authored deviation, built behind its flag.
- **Grants.** Unless a line says "debug receipt", every capture came from a real server grant. A debug receipt is presentation-only (`FeedbackDebug` "Fire").

### Global checks

- **Mute: verified.** With `SettingSoundEffects` and `SettingMusic` false, the Music, UI and WorldSFX buses drop to volume 0. Turning the settings back on restores 0.5, 1 and 1.
- **Sound files.** All 23 Studio-local cues load. SignatureCast is owned by the move audio. ZoneStinger stays Open.
- **No listening pass yet.** No cue has been checked by ear, so cue timbre and weight against the [cue sheet](#sound-cue-sheet) stay **Open**.
- **Reduced effects.**
  - Verified on W1: the wash peaks at about 50% white (`W1-reduced-wash.jpg`).
  - Every VfxPlayer system takes `Settings.Quality()`.
  - The other rows have only been code-reviewed in their reduced path, not captured. **Open.**
- **World UI rule: mechanically verified.** All 23 feedback BillboardGuis checked in Play have zero pixel offsets in `Size`, a finite `MaxDistance` of 36, 44 or 60 studs, and `AlwaysOnTop = false`.
  - The visual 1:2 distance pair and cutoff crossing could not be shot, because Studio's camera override did not hold in Play. **Open.**
- **Video unavailable.** The C: drive was full (3.8 GB free), so the Studio video recorder failed. Every motion judgement below comes from stills at 0.1–0.5 s intervals.

### Corrections the pairing made to this catalog

- **Toast type size.** The reference toast cap height is about 4% of picture height (Fresh 16:31, 24:27.8), not 1.2–1.5%.
- **Refusal line spacing.** Repeated refusal lines step about 5.6% of picture height, not 3%.
- **F4 position.** The streak chip ("12x", the drain bar and "+22% MULT") rides over the enemy being fought, beside its plate (A 02:24). It does not sit over the avatar. The build follows the footage and falls back to the avatar when no enemy is within 30 studs.
- **F5 position.** The "LEVEL N!" label sits about 72% of the way down the picture, just above the move row and drawn over it.

### Niagara bake (2026-11-28, second pass)

21 systems were authored in Unreal 5.8.4 Niagara, in the project `D:\Roblox\SuperheroPets\vfx\unreal\FeedbackVFX`, at `/Game/FeedbackVFX/<Family>/NS_<System>`. A system can have a Body layer, a Ground layer, or both: 37 layers in all.

- **Baked:**
  - Loot: LootSpark, PickupPop, ChestBeam, ChestOpen, ChestBurst, PackShimmer, PenTick.
  - Combat: BossKOFlash, HitSpark, DeathBurst.
  - Progress: LevelUpRing, RebirthBurst.
  - Travel: TeleportCore, PortalSwirl, GateRunes, GateOpenPulse.
  - Station: RepPuff, DismountShock.
  - Collection: PlacementLand, EvolveBurst, LegendaryRays.
- **Pipeline.** Each sheet is a 4×4 grid of 16 frames. They are installed into Studio content and bound by `FeedbackVfxSheets.luau` and `VfxTemplates.luau`.
- **Verified in Studio Play:**
  - All 21 templates report `NiagaraBake = "local"` and play.
  - Ground layers lie flat on the floor.
  - Brightness reads on grass.
  - Captures: `D:\Roblox\SuperheroPets\feedback\captures\NG-*.jpg`.
  - Rows marked **Niagara baked (uploaded)** play the baked sheets.
- **Uploaded (2026-11-28).** All 37 sheets were uploaded as Roblox images and cleared moderation. `install_feedback_sheets.py --ids` bound them in `FeedbackVfxSheets.luau`; the id map is `D:\Roblox\SuperheroPets\vfx\feedback\uploaded_ids.json`. In Play all 37 preload with Success, and the GateOpenPulse ground ring draws from its uploaded id (`NG-uploaded-GateOpenPulse.jpg`). Live servers use the ids. In Studio the server sets `FeedbackVfxLocalSheets`, so Studio reads the identical local files first; clear that attribute to test the ids there. The installer now runs stylua after it writes the module.
- **Chained sheets (2026-11-28, takes 04–05).** Fourteen long effects now chain 2–4 Grid4x4 sheets of 256 px cells. A Roblox flipbook tops out at Grid4x4 in a 1024 px upload, and an 8×8 grid would halve the cell resolution.
  - **New frame rates:**
    - GateRunes 5.3 → 21 fps
    - TeleportCore 6.8 → 27 fps
    - ChestOpen, PortalSwirl and PackShimmer 8 → 24 fps
    - GateOpenPulse 8.4 → 25 fps
    - RebirthBurst 8.9 → 27 fps
    - EvolveBurst 10 → 30 fps
    - ChestBurst 10.7 → 32 fps
    - LegendaryRays 14.5 → 29 fps
    - LootSpark and PlacementLand 17.8 → 36 fps
    - ChestBeam and DeathBurst 20 → 40 fps
  - **Playback:**
    - One-shots emit sheet k after (k − 1) passes.
    - Loops are cycled by `VfxTemplates.SetLooping`.
    - A sheet that hands over lives 35 ms longer and fades over that tail, so neighbouring sheets overlap instead of leaving an empty frame.
  - **Uploads:** all 66 sheets are uploaded, have cleared moderation and are bound in `FeedbackVfxSheets.luau`. The id map is in `D:\Roblox\SuperheroPets\vfx\feedback\chain_ids.json`.
  - **Verified:**
    - **Private duplicate Play:** 70 one-shot handoffs (10 TeleportCore and 10 ChestOpen runs) overlap by 16–43 ms with no gaps. Without the 35 ms overlap the same runs would range from −19 to +8 ms, so some handoffs would blink for a frame.
    - **Cloud place 80629123213061 Play:** the scripts are synced and already saved through Team Create. TeleportCore, GateRunes and LootSpark build their chained sheets with the handoff fades, and a teleport fired with no presenter failure.
  - **Open:**
    - **Visual review:** Studio video and screen capture failed in every window on 2026-11-28.
    - **Loop handoffs:** checked only by their layout, because their emit times can't be traced.
    - **Texture memory:** 66 textures instead of 25 for these effects.
- **Still Open:**
  - Per-effect comparison against the reference frames.
  - A reduced-effects capture.
  - Low frame rates for long effects. Each sheet is 16 frames: ChestOpen plays at 8 fps, TeleportCore at 6.8 fps, GateRunes at 5.3 fps. The stage plans asked for two sheets on five systems.
  - Rising motes bunch in DeathBurst and PlacementLand.
  - Body lift does not follow the `scale` option on BossKOFlash.

### Rows

| ID | Status | Native evidence | Notes |
| --- | --- | --- | --- |
| L1 | Niagara baked (uploaded) | `L1-far-v2.jpg`, `L1-close-v2.jpg` | **Reworked after owner feedback.** The rework has three parts:<ul><li>Coins are small brass discs with an ink outline. Power pieces are flat violet star sprites.</li><li>The loot stays in a tight 2–4 stud ring. Each piece hops low and bounces once or twice.</li><li>Pickups are staggered and home in on the moving avatar. The wallet steps on each arrival.</li></ul>Stars fall back to frame art because EditableImage is unavailable. LootSpark and PickupPop are placeholders. Smoothness has not been judged in motion, because video failed. **Re-check needed.** |
| L2 | Open | none | No field-chest system exists. |
| L3 | Niagara baked (uploaded) | `L3-guardian-KO-T3-F7.jpg`, `L3-chest-open.jpg` | **Verified on a real guardian K.O. and chest open:**<ul><li>the K.O. milestone</li><li>the chest beam timing</li><li>the "Apprentice Dispatch ×1 · 1/5 carried" line</li><li>the pack label</li></ul>BossKOFlash, ChestBeam, ChestOpen and PackShimmer are placeholders. The K.O.-to-chest delay is 0.6 s per the catalog, but footage A suggests 0.1–0.2 s. **Open.** |
| L4 | Rebuilt 28 Nov 2026 (orbit), Play-checked numerically | none yet: the display was asleep, so no Studio window rendered | Carried cards now orbit instead of riding on the back. In Play: each card lands beside the chest, rests, flies in and joins the orbit at 2.6 studs, torso height, facing out (dot 0.99). Two cards sit 180° apart and three ease to 120°; banking clears them. The fraction appears at the K.O., while Fresh 05:54.5 shows the carry slot at K.O. too. **Visual capture open.** |
| L5 | Open | none | The server now emits an empty ChestOpened when a full bag touches a chest. Not exercised in Play. |
| L6 | Open | `W1-wash.jpg` | The bank toast and the badge ("1") are verified. The flight and "+1 PACK!" ran under the wash. They now wait for the wash to clear, but that fix has not been re-captured. |
| L7 | Open | none | No PenTick presenter was built. |
| L8 | Open | none | No system exists. |
| F1 | Done | `F1-W3-training.jpg` vs `ref\feedback\F1.jpg` | Size about 3–4% of picture height. Scatter runs from the floor to above the head. The icon is on the right. About 4 floaters are alive at once, against the reference's 6–10, because the server training tick is 0.25 s (gameplay). |
| F2 | Open | earlier captures | Cash and Power are now single labels stacked LEVEL UP → +$ → +Power, as in A 02:15.2. Re-capture after the layout fix. |
| F3 | Done | `L1-close-v2.jpg` | Red-orange italic "K.O.!" at each target. Damage numbers keep the 52/70-stud cutoffs. |
| F4 | Open | earlier captures | Re-anchored to the nearest live enemy after the pairing. Re-capture needed. |
| F5 | Niagara baked (uploaded) | `F5-H2-level.jpg` vs `ref\feedback\F5.jpg` | The label, its position and the fading ghost copies are verified. LevelUpRing is a placeholder. |
| F6 | Open | none | Presenter built for Upgraded receipts from the new economy code. Not exercised. |
| F7 | Done | `L3-guardian-KO-T3-F7.jpg` | Crown, name and italic "Respawns in M:SS" with the bar. |
| H1 | Done | `L1-far-v2.jpg`, `W1-wash.jpg` | The wallet is held during the stream, steps on each pickup and lands on the server value. |
| H2 | Done | `F5-H2-level.jpg` | Level, maximum and bar wrap change in the same frame. The star swells. A "+N" tag rides the bar's edge. |
| H3 | Done | `W1-wash.jpg` | The Pets badge "1" appears after the bank. |
| H4 | Open | none | The rebirth system now exists (economy session) but is not wired to the meter feedback. |
| H5 | Open | none | Tenths countdown is coded but not captured. |
| H6 | Done | `H6-flag-LowHpPulse-OFF.jpg` | No warning at 20% HP, as in the reference. See the flag table below. |
| H7 | Open | none | No buff system is wired. |
| H8 | Open | none | Banner is coded but not captured. |
| T1 | Done | `L3-chest-open.jpg` vs `ref\feedback\T1.jpg` | Information line about 4% cap height, top centre, no panel. |
| T2 | Done | `T2-flag-ToastLanes-OFF.jpg` vs `ref\feedback\T2.jpg` | Three red refusal lines, each about 5.6% lower. |
| T3 | Niagara baked (uploaded) | `L3-guardian-KO-T3-F7.jpg` | "The way to Relay Grove is open!" fires once, on the guardian clear. GateOpenPulse is a placeholder. |
| T4 | Open | none | Presenter built for GearChanged. Not exercised. |
| T5 | Open | none | No data source for hints. |
| T6 | Open | none | No purchase system. |
| T7 | Done | `T7-zone-title.jpg` vs `ref\feedback\T7.jpg` | Letter-by-letter reveal on a soft band. Suppressed while a panel is open. The stinger is Open. |
| G1–G3 | Open | none | Fixture mode only; no live tutorial exists. |
| G4 | Open | none | No shrine system. |
| C1 | Niagara baked (uploaded) | `L1-close-v2.jpg` | Hit flash plus HitSpark placeholder. Knock-up and ragdoll are not implemented in EnemyAnimator. **Open.** |
| C2 | Open | none | The "!" was recoloured red. The moment was not captured, because mobs aggro before the shot. |
| C3–C5 | — | — | Owned by the enemy and pet move phases. |
| C6 | Niagara baked (uploaded) | `C6-death.jpg` vs `ref\feedback\C6.jpg` | Pale avatar, ring, no flash, HUD stays up. The DeathBurst Niagara bake is pending. The RECOVER PACKS modal is Open (no recovery product). |
| W1 | Niagara baked (uploaded) | `W1-wash.jpg`, `W1-reduced-wash.jpg` vs `ref\feedback\W1.jpg` | The white wash covers the HUD and clears at home. Reduced effects give a 50% wash. PortalSwirl and TeleportCore are placeholders. Our server teleports immediately, while the reference has about 2 s of shrink and hold first. **Open.** |
| W2 | Niagara baked (uploaded) | none | GateRunes loop on open gates. Not captured. |
| W3 | Niagara baked (uploaded) | `F1-W3-training.jpg` | The held training line matches the reference's size and position. **Owner decision (2026-11-28):** training is AFK and trains automatically, so the line reads "Auto-training! Step off the deck to stop" instead of a jump instruction. The server stops training when the avatar leaves the deck. The capture still shows the earlier wording. RepPuff and DismountShock are placeholders. The dismount shock fires when `BatTraining` goes false. |
| W4, W5 | Open | none | Trails and auras now render from the economy session's controller. Feedback handles the T4 toast only. |
| W6 | Flagged-for-owner | `W6-flag-RebirthBurst-*.jpg` (debug receipt) | The reference hard cut is the default. |
| W7 | Open | none | Bob added. Not captured. |
| P1–P5 | Open | `ref\feedback\P2.jpg` | The takeover opens. The tear gesture cannot be driven by automated input, so it needs a manual pass. Sounds are routed to the UI bus. Collect flight is fixed for HUD scale. |
| P6 | Done | `P6-prompt-dim.jpg` | Prompt over a dimmed panel. |
| P7, P8 | Open | none | PlacementLand and stagger are coded but not captured. |
| P9 | Flagged-for-owner | `P9-flag-EvolveBurst-*.jpg` (debug receipt) | The default grey blink matches the reference. With the flag on, the tile looks almost the same. **Weak.** |
| P10–P12 | Open | none | Not captured. |
| M1 | Done | `M1-flag-MenuFirstFrame-OFF-frame1.jpg`, `M1-open-settled.jpg` | Empty dark body first, contents 0.25 s later. Close motion is Open; it needs callers to keep the shell mounted. |
| M2 | Open | none | Click and brighten are coded but not captured. |
| M3–M7 | Open | none | No system, or not captured. |

### Owner flags

All six flags default to the reference behaviour. None is enabled.

| Flag | Before (reference) | After (proposal) | Notes |
| --- | --- | --- | --- |
| ToastLanes | `T2-flag-ToastLanes-OFF.jpg` | `T2-flag-ToastLanes-ON.jpg` | Milestone lane above the information/error lane. |
| LowHpPulse | `H6-flag-LowHpPulse-OFF.jpg` | `H6-flag-LowHpPulse-ON.jpg` | Subtle rust edge pulse below 25% HP. |
| RebirthBurst | `W6-flag-RebirthBurst-OFF-debugreceipt.jpg` | `W6-flag-RebirthBurst-ON-debugreceipt.jpg` | Toast and wash. The burst is a placeholder. |
| EvolveBurst | `P9-flag-EvolveBurst-OFF-debugreceipt.jpg` | `P9-flag-EvolveBurst-ON-debugreceipt.jpg` | The on-state is barely distinct and needs the Niagara bake. |
| MenuFirstFrame | `M1-flag-MenuFirstFrame-OFF-frame1.jpg` | `M1-flag-MenuFirstFrame-ON-frame1.jpg` | Contents appear in the first frame. |
| PickupSounds | none | none | Audio only. Coded with rising pitch, but not listened to. |
