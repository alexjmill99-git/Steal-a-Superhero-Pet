# Observation brief for a footage sweep

Give this brief to whoever sweeps a segment of a recording, together with a task block naming the recording alias, the time range, the sheet numbers that cover it, the game viewport rectangle (or a request to measure it) and a report path under `D:/Roblox/SuperheroPets/reports/`. Build the sheets first with `python tools/reference_frames/refshot.py sheets <alias> --every 2`. Segments of about five minutes work well. The sweep is independent on purpose: the reader does not see earlier notes, so a second reading can confirm or contradict them.

Everything below the line is the brief as handed over.

---

## The brief

We are studying the Roblox game **Steal a Superpower!** to learn exactly how it plays: its rules,
numbers, pacing, screen structure and feedback. Designers will work from your written record without
watching the video. Anything you leave vague they will have to guess, so be concrete: exact words,
exact numbers, timings, counts, sizes and positions.

This is an independent pass. Do **not** read anything under the repository's `reference-analysis/`
folder. Report only what is visible. When a reading is uncertain (blurred, partly covered, tiny), say
so and give the timestamp, rather than guessing silently. Never fill a gap with what "probably"
happens.

### What the game is (so you know what you are looking at)

Each player owns a home plot in a shared hub. A bench on the plot trains **Power** (one number; it
also fills a level bar). Fields with ordinary enemies lead to boss courts. Beating a boss gives a
sealed **card pack** that follows the avatar ("carry n/5"). A small portal takes packs home safely; a
big gate leads to the next region with the packs at risk. Dying loses carried packs. At home, packs
are opened into **cards**; one card is equipped (it sets the attack moves) and others stand on
**holders** on the plot earning cash per second. There are vendor stalls (trails, auras, potions),
a shop, upgrades, rebirth, an index, daily rewards and Robux offers.

### How to look

All scratch files live under `D:/Roblox/SuperheroPets/`. Do not write anything into the repository.

1. **Contact sheets (start here).** `D:/Roblox/SuperheroPets/sheets/<video>/sNNNN.jpg`. Each sheet is
   a 2x2 grid of consecutive frames with the clock time printed on every tile. Your task tells you
   which sheet numbers cover your segment. Read **every** sheet in your range, in order, with the Read
   tool. This is your coarse pass; take notes as you go.
2. **Single frames at half resolution.** `D:/Roblox/SuperheroPets/frames/<video>/iNNNNN.jpg` (1716 px
   wide). The task gives the time step. Use these when a sheet tile is too small.
3. **Native-resolution detail (use generously).** From the repository root, run:

   ```
   python tools/reference_frames/refshot.py frame <video> 12:34.5                       # full native frame
   python tools/reference_frames/refshot.py frame <video> 12:34.5 --crop 0,0.2,0.15,0.6  # crop x,y,w,h as fractions of the frame
   python tools/reference_frames/refshot.py sheet <video> 02:39 02:45 --every 0.5 --cols 4 --tile 858   # sub-second sequence
   ```

   Each prints the written file path; Read that path. Sheet tiles are not sharp enough for small
   labels, prices or panel text: crop every panel, every price, every label you transcribe. Use
   sub-second sheets to time attack warnings, popups, transitions and animations.

### Geometry

The recordings capture the whole Windows desktop. The game viewport is the area between a thin title
strip at the top and the Windows taskbar at the bottom; your task gives the viewport rectangle or
asks you to measure it. Give UI positions as percentages of the **game viewport**:
`left%, top%, width%, height%`, and say which screen edge or centre the element hugs. The avatar is
roughly 5 studs tall; use it as the ruler for world sizes and distances, and use walking time between
landmarks as a second measure.

Describe colours in plain words (for example "violet header, lime button"). Describe lettering by
look (heavy rounded, white with dark outline, all caps and so on).

### What to write

Write your full record as Markdown to the report path given in your task. Use these sections, in this
order. Leave out a section only if nothing in your segment relates to it.

1. **Timeline** — `mm:ss` (or `mm:ss.s`) → what happens. One row per notable change. Include every
   objective/tutorial text change verbatim, every panel opened/closed, every region entered, every
   boss fight start/end, every death, every purchase or prompt.
2. **HUD** — every persistent on-screen element: what it is, position box, which edge it hugs, shape,
   what it shows, and how it changes in your segment (new buttons, badges, timers, values). Describe
   the whole HUD from your clearest frame even if it was already on screen when your segment began,
   and cite that timestamp.
3. **Panels, menus and popups** — one subsection per distinct surface: how it was opened, position
   box, structure (header, tabs, grid, list rows, footer), every text string verbatim, every price,
   button states (selected, locked, owned, affordable or not), badges, and any animation you can see
   across frames. Cite the clearest timestamp for each.
4. **World and map** — for each area seen: the on-screen name, ground, boundaries, structures, prop
   types with rough counts and how they are spread, landmarks, gates and portals (look and size
   against the avatar), paths, water, sky and lighting. Say how areas connect, which way the player
   travelled, and how long each crossing took at what walk speed if shown. For the home plot and hub:
   plot shape and size in avatar heights, holders (count, rows), bench, signs and their text, boards,
   vendor stalls, neighbouring plots, and what stands next to what. Cite the clearest wide views.
5. **Enemies and bosses** — for each type: name, look, overhead labels (name, level, HP numbers),
   group sizes and spacing, behaviour (idle, alert, chase, attack, giving up), attack warnings (shape,
   size against the avatar, seconds from appearing to the hit), damage taken by the player, defeat
   effects, drops, respawn timers. Time each boss fight from first hit to defeat.
6. **Player combat and movement** — the ability bar (slots, key labels, cooldown display), each
   attack's effect, reach and rhythm, damage numbers and values, streak or combo counters, crits,
   healing/regeneration rate, walk speed, trails and auras.
7. **Feedback** — floating numbers, banners, toasts (verbatim), level-up effects, pickups and where
   they fly, tutorial arrows, objective pointers, pack-carrying visuals, the pack-opening sequence
   step by step with timings.
8. **Numbers** — a table of HUD readings through your segment (time, level, XP current/needed,
   Power, HP current/max, cash, rebirths, carried packs, anything else shown), at least every 20
   seconds and around every change. Then separate tables for prices, per-second rates, gains per
   action (for example Power per bench rep and seconds between reps), multipliers, timers, enemy HP.
9. **Robux offers** — each offer: where it sits, when it appears, exact wording, price, what happens
   when clicked if shown.
10. **Uncertain or illegible** — things you could not read or are unsure of, with timestamps.
11. **Easy to miss** — details that shape how the game plays or feels and would likely be overlooked.

When you finish, reply with: the report path, a 10–15 line summary of the most important findings,
and the timestamps of the clearest views of (a) each panel and (b) each world area in your segment.
