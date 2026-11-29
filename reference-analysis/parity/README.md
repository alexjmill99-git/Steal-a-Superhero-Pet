# Parity notes

These notes began with a second reading of the five recordings available on 2026-11-27, after the 41-minute fresh-profile session arrived. They trace observations about *Steal a Superpower!* and the companion reference game to a recording and time. The agent skills `reference-parity`, `world-build`, `interface-build` and `gameplay-build` (in `.claude/skills/` for Claude and `.agents/skills/` for Codex) read from here.

## What we match and what we make our own

*Steal a Superhero Pet* should play like the reference and look like its own game.

| Taken from the reference, with evidence | Our own, always |
| --- | --- |
| Rules and state changes | Names of the game, regions, enemies, bosses, pets, packs and items |
| Numbers: prices, rates, curves, HP ladders, multipliers, timers | Creature, enemy and boss designs; every model and texture |
| Pacing: time to each first, fight length, travel time | Map geometry, architecture, landmarks and props |
| Encounter mechanics: warning shape, wind-up, size, damage against max HP | UI skin: palette, type, icons, panel chrome, illustration |
| Screen structure: which surfaces exist, what each shows, where, in which states | Wording of every string; music and sound |
| Spatial structure: region order, crossing times, group sizes, sightlines, adjacency | |

The notes below describe the reference's look where that helps someone find or recognise a moment in the footage. Those descriptions are for navigation. They are not a brief for our art. Reference names (Noob King, Slugger, Frozen Peaks and so on) are used here as lookup keys only; the game's own names live in the [production spec](../build/README.md).

The owner's pet rules override the reference wherever they differ: [confirmed decisions](../14-superhero-pets.md).

## Contents

**Status on 2026-11-27.** The pack opening study, observation brief and [open Slugger recording questions](open-questions.md) are available alongside this index. The other seven notes in the table are planned. Use the recordings and raw sweep reports under `D:\Roblox\SuperheroPets\reports\`. Reports `fresh-1` to `fresh-4`, `fresh-6` to `fresh-8` and `a-1` are complete. The other sweeps stopped early. Verify numerical readings with a native crop.

| Question | Note |
| --- | --- |
| How does each pack-opening animation and effect play, and what differs in Studio? | [Pack opening, from inventory to collection](pack-opening.md) |
| Where do I see physical eyes, stepped coats, wing panels and stud coverage? | [PetReference3 art study](pet-reference-3.md) |
| Where does Pet 2 show following, target focus, companion recovery and studded art? | [Pet 2 session log](pet2-session-log.md) |
| Where in the footage can I see a given thing? | [Seek index](seek-index.md) |
| What happened in the long session, in order, and how fast? | [Fresh session log](fresh-session-log.md) |
| What are the rules, prices, curves and timers? | [Systems and numbers](systems-and-numbers.md) |
| How is the world organised and how big is each part? | [World structure](world-structure.md) |
| How do enemies, bosses and the player's kit behave? | [Encounters and combat](encounters-and-combat.md) |
| What is on each screen, where, and in which states? | [Interface structure](interface-structure.md) |
| Where do earlier chapters or the build spec disagree with the footage? | [Corrections](corrections.md) |
| What can the footage not settle? | [Open questions](open-questions.md) |
| How do I sweep a new recording the same way? | [Observation brief](footage-brief.md) |

## Recordings

| Alias | File | Length | Window | Covers |
| --- | --- | --- | --- | --- |
| `fresh` | GameReferenceFresh.mp4 | 40:58 | 3432 × 1370 game view inside a desktop capture (about 2.5:1) | A new profile from the intro to level 165: seven regions, seven rebirths, the Worlds panel, every vendor |
| `a` | BaseGameReference.mp4 | 11:48 | 3430 × 1438 full frame (about 2.4:1) | A level 1 start with a full scroll of the Shop, four regions, a death in the fourth |
| `b` | GameReference2.mp4 | 0:33 | 3428 × 1438 | Bench levels 20 to 23 and native purchase prompts |
| `c` | BaseGameReference2.mp4 | 3:12 | 2558 × 1438 (about 16:9) | Moving a card between holders and the equipped slot, fusing, a paid level |
| `pet` | PetReference.mp4 | 1:42 | 3438 × 1438 | A different game: companions following and fighting, a fenced pen, a drum |
| `pet3` | PetReference3.mp4 | 2:15.87 | 3436 × 1366 | Pet body and face construction, regional color and relief across multiple body plans |
| `pet2` | PetReference2.mp4 | 2:29.2 | 3436 × 1394 | Companion reference camp tour, Canyon and Meadow fights, and studded creature close-ups |

`python tools/reference_frames/refshot.py list` prints these with their current lengths. A frame pulled with `refshot.py frame` can sit about one second earlier than the same clock label on a contact sheet, so allow a second either way when seeking.

## How the readings were made

Each recording was cut into timestamped contact sheets (four frames per sheet, two seconds apart) and swept in five-minute segments by separate readers who had not seen the earlier chapters, using the [observation brief](footage-brief.md). Their records were then cross-read, and the numbers these notes rely on were re-checked against native-resolution crops. Items that were read only from small sheet tiles are marked **unconfirmed**.

Status words used throughout:

- **Observed**: visible in the footage at the cited time.
- **Inferred**: a reading of what was observed; the observation is given.
- **Open**: the footage cannot settle it.
- **Unconfirmed**: seen once at low resolution and not yet re-checked.

HUD numbers are short-format and rounded, so "17.6K" stands for anything from 17,550 to 17,649.

## Keeping these notes true

When new footage contradicts a line here, fix the line, add the old and new readings to [corrections](corrections.md), and update whichever spec line relied on it. When a question in [open questions](open-questions.md) is answered, move the answer into the relevant note and delete the question. Scratch frames, sheets and sweep reports live under `D:\Roblox\SuperheroPets\`, outside the repository.
