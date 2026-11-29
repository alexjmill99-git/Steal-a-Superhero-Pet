---
name: interface-build
description: Build, lay out, restyle or review the HUD, menus, popups, tutorial prompts and on-screen feedback of Steal a Superhero Pet so each screen has the same job, contents, hierarchy, states and flow as the reference footage, drawn in our own visual style. Use for any UI request, including the HUD, pets and packs menus, pack opening, shop, index, upgrades, rebirth, rewards, worlds, vendor panels, death and recovery, and "make this screen match the reference".
---

# Interface build

A reference screen is a list of decisions: what is on it, in what order, how big against its neighbours, in which corner, in which states, and what happens next. Match those decisions. The skin on top is ours.

Follow [reference-parity](../reference-parity/SKILL.md) for finding and citing footage. This skill decides what a screen must contain and how it behaves. When `$roblox-ui-design` is installed, use it alongside for visual craft and native fidelity checks.

## Match and own

| Match to the footage | Design ourselves |
| --- | --- |
| Which surfaces exist and what opens each | Palette, typography, icon art, illustration |
| The screen zone each HUD group lives in and which edge it hugs | Panel chrome, button shapes, textures, borders, shadows |
| What every surface shows: fields, counts, prices, timers, in their order | The wording of every label, toast and tutorial line |
| Relative prominence: what is biggest, what is secondary | Names, portraits, pack and pet art |
| States: empty, locked, owned, equipped, affordable or not, on cooldown, claimed | Motion style and sound |
| When each element first appears during the first session | |
| Feedback events: what gets a popup, a banner, a toast, a badge, and for how long ([feedback catalog](../../../reference-analysis/build/phases/15-feedback-effects-catalog.md)) | |

Use the art tokens and type in [build/03](../../../reference-analysis/build/03-interface-and-restyle.md) unless the owner gives a new art direction. Do not sample the reference's colours, trace its icons or reuse its strings. Left menu rail, top-centre health and objective, and a bottom-centre action row and level bar are genre conventions and stay; the look of each piece does not.

Re-theme content as you go: cards become pets, the Abilities menu becomes Pets, holders become pen places, the bench becomes the training station, Fuse and Merge become Evolve, and the equipped card becomes the primary pet. Each active pet has a stud-sized HP bar with a finite viewing distance. Show plot healing progress on a downed pet. [Pet decisions](../../../reference-analysis/14-superhero-pets.md) govern.

## Workflow

1. **Read the surface's entry** in [interface structure](../../../reference-analysis/parity/interface-structure.md).
2. **Pull every state of it** from the footage, not one frame: closed and open, each tab, scrolled, empty and populated, before and after the action. Crop panels at native resolution to read them.
3. **Write the element sheet.**

   | Element | Shows | Zone and edge | Size against neighbours | States seen | Ours |
   | --- | --- | --- | --- | --- | --- |

   Give positions as a percentage of the game viewport, and say whether the element hugs an edge or the centre. Most footage is an ultrawide window (about 2.5:1); recording C is about 16:9. An element at "x 2–14%" on ultrawide is an edge-hugging group of fixed size, not a 12%-wide column on every screen. Use C to tell edge-anchored from centred from height-scaled, and record which.
4. **Build** in the project's React stack under `src/client`, against the Roblox safe area.
5. **Capture ours** in Studio play at an ultrawide window, at 16:9 and at a phone-landscape size, in the same states you pulled from the footage.
6. **Compare element by element** against the sheet, not by overall impression:
   - every element present, in its zone, hugging the right edge;
   - the same reading order and the same thing biggest;
   - every state reachable and visibly different;
   - the same thing happens next when it is used;
   - nothing in the reference's centre-of-screen clear area is covered in ours.
7. **Check distinctness** with the two captures side by side: palette, type, icons and chrome are ours, and no string is theirs.
8. **Report** the element sheet with the Ours column filled, differences made on purpose, and what is Open.

## Things the footage cannot tell you

- **Touch layout.** No mobile recording exists yet. Propose from Roblox conventions, keep thumbs clear, and mark it Open until the owner records one.
- **Hit areas, fonts and exact insets.** A picture shows painted bounds only.
- **Controller focus order.** Ours to design.
- **Whether a prompt appears for every player** or only in the recorded state. Record the trigger you saw and say it is one observation.

## Checks that catch the usual misses

- Objective text and toasts get separate lanes; in the footage they sometimes overlap, and ours should not.
- A cooldown, a lock and an unaffordable price each look different from "ready".
- Inspecting a pet, equipping it and assigning it to the pen are three different actions with three different results on screen.
- Offers that appear only after the tutorial in the footage appear only after the tutorial in ours.
- Numbers use the same short format and rounding the footage shows (K, M, B, T) and stay readable at the largest values in the session logs.
- A native Roblox prompt closing returns the player to exactly where they were.

Save scratch captures under `D:\Roblox\SuperheroPets\`. Claude has a twin of this skill at `.claude/skills/interface-build/`; apply edits to both.
