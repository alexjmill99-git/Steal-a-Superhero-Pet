---
name: reference-parity
description: Ground a Steal a Superhero Pet feature in the Steal a Superpower! reference footage before building, tuning or reviewing it. Use when a request says match, replicate, "like the original" or "as in the reference", when building or changing any system the reference game has (training, fields, bosses, packs, pets, pen income, shops, rebirth, HUD, menus), when an existing doc and the footage disagree, or when new reference footage arrives. The world-build, interface-build and gameplay-build skills extend this for their areas.
---

# Reference parity

*Steal a Superhero Pet* should **play** like *Steal a Superpower!* and **look** like its own game. This skill keeps the first half honest: every rule, number and timing we claim to have taken from the reference is traced to footage someone actually looked at.

## Two layers

| Take from the reference, with evidence | Make our own, always |
| --- | --- |
| Rules and state changes: the carry, bank and lose loop, capacity, respawn, gates, fusion, rebirth | Names of the game, regions, enemies, bosses, pets, packs and items |
| Numbers: prices, rates, curves, HP ladders, multipliers, timers | Creature, enemy and boss designs; every model and texture |
| Pacing: time to each first, seconds between rewards, fight length, travel time | Map geometry, architecture, landmarks and props |
| Encounter mechanics: warning shape, wind-up, size against movement speed, damage against max HP | UI skin: palette, type, icons, panel chrome, illustration |
| Screen structure: which surfaces exist, what each shows, in what order, in which screen zone, in which states | Wording of every string; music and sound |
| Spatial structure: region order, field size as crossing time, group sizes, court floor against warning sizes, sightlines, what stands next to what | |

When a request asks for a near-identical copy of something in the right-hand column, build our own version to the left-hand column's measurements and say plainly that you did. A capture of our game should never pass for a screenshot of theirs.

The owner's pet rules sit on top of both columns and win over the reference: [confirmed decisions](../../../reference-analysis/14-superhero-pets.md).

## Where the evidence is

| Source | Use it for |
| --- | --- |
| Five recordings in the repository root. Run `python tools/reference_frames/refshot.py list` for aliases and lengths. | The only thing that settles a question |
| [Parity notes](../../../reference-analysis/parity/README.md) | Where to look, what was measured, what is still open. Start at the [seek index](../../../reference-analysis/parity/seek-index.md). |
| Chapters 01–16 in `reference-analysis/` | Earlier timestamped observations of recordings A, B, C and Pet |
| `reference-analysis/build/` | The production spec. Much of it is proposal; it says so line by line. |

Order of trust: the owner's direct decision, then footage you looked at in this session, then the parity notes, then the older chapters, then build proposals. When two disagree, say which and why, and correct the document that is wrong in the same change. [Known corrections](../../../reference-analysis/parity/corrections.md) lists the disagreements already found.

## The loop

1. **Break the feature into claims you could check.** "The bench works like the reference" becomes gain per rep, seconds between reps, what the sign shows, the upgrade price ladder, what interrupts it.
2. **Find the footage** for each claim in the seek index. No entry means search the session logs, then the sheets.
3. **Look for yourself.** Prose summarises; footage settles. Pull frames before you build anything involving a number, a timing, a layout or a sequence:

   ```
   python tools/reference_frames/refshot.py frame fresh 12:34.5                        # full native frame
   python tools/reference_frames/refshot.py frame fresh 12:34.5 --crop 0,0.2,0.15,0.6   # x,y,w,h as fractions
   python tools/reference_frames/refshot.py sheet fresh 02:39 02:45 --every 0.5 --cols 4 # time an animation
   ```

   Each prints a path under `D:\Roblox\SuperheroPets\ref\`; open it with your image viewer. Crop anything you transcribe. Half-size frames misread small numbers.
4. **Write a parity sheet** in your reply before building. Keep it short.

   | Claim | Reference (recording, time) | Ours | Difference on purpose | Status |
   | --- | --- | --- | --- | --- |
   | Reps land every … s | fresh 08:12–08:20 | … | none | Observed |

   Status is one of **Observed** (you saw it), **Inferred** (say from what), **Proposal** (ours to choose), **Open** (footage cannot settle it), **Owner** (decided by the owner).
5. **Build.** Tag tuned values with where they came from; see gameplay-build.
6. **Measure ours the same way** you measured theirs: the same reading, the same starting state, a number against a number. Each area skill lists its checks.
7. **Report** what matches with its evidence, what differs on purpose, what differs and is not fixed, and what stays open. A mismatch you could not fix is a finding, not a footnote.

## When the footage cannot settle it

Follow the project instruction in `AGENTS.md`. Check the recordings and notes first. If the answer is not there, mark the behaviour **Open**, pick a working assumption if the work needs one and label it as such, carry on with whatever does not depend on it, and ask the owner for a recording. A useful request names the starting state, the actions, and the before and after values or screens to hold on camera. Add it to [open questions](../../../reference-analysis/parity/open-questions.md).

Mobile is not recorded yet. Touch layout is **Open**: propose it from Roblox conventions and never describe it as reference behaviour.

## Sweeping a lot of footage

Build timestamped contact sheets once, then read them in order before pulling single frames:

```
python tools/reference_frames/refshot.py sheets <alias> --every 2
```

Sheets land in `D:\Roblox\SuperheroPets\sheets\<alias>\`; sheet N starts at N × 8 seconds. Work in segments of about five minutes and write each segment's record with the [observation brief](../../../reference-analysis/parity/footage-brief.md) so every pass reports the same things. When the session can delegate, give each segment to a separate agent on a lighter model and keep the synthesis in the main thread. Treat a segment record as a lead: re-check any number you intend to rely on with your own crop before it goes into the parity notes.

## When a new recording arrives

1. Add its alias to `VIDEOS` in `tools/reference_frames/refshot.py` and its filename to `.gitignore`.
2. Build sheets, sweep it as above, and write a session log beside the existing ones in `reference-analysis/parity/`.
3. Update the seek index, close any open question it answers, and add to corrections where it contradicts an earlier note. Then fix the spec lines that relied on the old reading.

## Housekeeping

Temporary files, frames and screenshots go under `D:\Roblox\SuperheroPets\`, never in the repository. Claim files through Agent Bridge and follow the [project Studio workflow](../../../AGENTS.md#parallel-studio-testing-and-main-place-integration) for private tests and shared turns. Claude has a twin of this skill at `.claude/skills/reference-parity/`; apply edits to both.
