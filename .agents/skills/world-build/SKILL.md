---
name: world-build
description: Build, block out, populate, dress or review the Steal a Superhero Pet map — hub, home plots and pens, training stations, vendor stalls, fields, boss courts, gates and portals, and the models in them — so the route, sizes, sightlines and encounter spacing match the reference footage while the geometry, landmarks, props and models are our own designs. Use for any map, region, plot, level-art or world-model request.
---

# World build

The reference world works because of a handful of measurable relationships: how long a field takes to cross, how many enemies stand in a group and how far apart the groups are, how much open floor a boss court has against the size of its warnings, and what the player can see from where. Match those. Draw everything else ourselves.

Follow [reference-parity](../reference-parity/SKILL.md) for finding and citing footage. This skill adds what to measure and how to check it in Studio.

## Match and own

| Match to the footage | Design ourselves |
| --- | --- |
| Route graph: hub → field → court → gate → next field, with a home portal at each court | The plan shape of every area, wall lines, elevation changes |
| Number and order of regions and worlds | Region names and themes' specific look: architecture, landmark, gate and portal designs |
| Field size as crossing time; court size against boss warnings | Every prop and model; materials, colours, lighting, sky |
| Enemy groups per field, group size, spacing between groups | Signage art and wording |
| Sightlines: what is visible from spawn, from a field entrance, from a court entrance | Decorative set dressing and its placement |
| Hub adjacency: which station stands next to which, and how far from the plot | |
| Plot function: ten earning places, a training station at the entrance, a management point | |

Common biome types (grassland, forest, desert, snow, volcano) are genre furniture and fine to share. A stranger comparing the two games should still see two different places.

Project rules that change the world from the reference: a fenced **pen** with roaming pets replaces the card holders, a **training station** facing the pen replaces the bench, the primary pet follows the avatar, and enemies target avatars only. See [pet decisions](../../../reference-analysis/14-superhero-pets.md).

## Workflow

1. **Read the area's entry** in [world structure](../../../reference-analysis/parity/world-structure.md). The coordinates in [build/02](../../../reference-analysis/build/02-world-combat-and-content.md) are an earlier proposal for a four-region launch; where the two disagree, the parity note and the footage win, and you say so.
2. **Pull reference views** of the area: entering it, mid-field, the court entrance, the court after the boss falls with portal and gate both in frame, and any wide turn of the camera. Use the timestamps in the seek index.
3. **Fill the metric sheet before placing a part.**

   | Metric | How to read it from footage | Reference | Ours |
   | --- | --- | --- | --- |
   | Field crossing time | Entrance to court at a steady run, with the walk speed in force | | |
   | Field width | Avatar heights across at the entrance and at the widest point | | |
   | Groups and group size | Count on the entry view and as the player advances | | |
   | Gap between groups | Seconds of running between first contact with each | | |
   | Court clear floor | Avatar heights from the boss to the nearest pillar or wall | | |
   | Largest warning | Lane length and width, disc radius, in avatar heights | | |
   | Portal to gate separation | Avatar heights, and whether both fit one camera view | | |
   | Visible from entrance | Boss, next gate, next region | | |

   Convert with two rulers. The avatar is about 5 studs tall. Walk speed is printed in the Trail Shop panel (30 before any trail), so distance in studs is speed × seconds at a steady run. Give a range when the two rulers disagree, and mark anything you could not measure as Open.
4. **Grey-box to the metrics only.** Plain parts, our own plan. Build in chunks with `execute_luau` in your targeted test copy or during a shared Studio turn. Parent each chunk once. Follow the [project Studio workflow](../../../AGENTS.md#parallel-studio-testing-and-main-place-integration) for integration and cleanup.
5. **Measure the grey box** before any art:
   - distances and counts with `execute_luau` in Edit;
   - crossing time in a play session with `start_stop_play` and `character_navigation`, at the same walk speed the reference reading used;
   - sightlines with `screen_capture`, placing the camera where the reference camera stood (behind the avatar at the entrance, at the court threshold, behind the chest).
   Put the readings in the Ours column. Fix the blockout, not the table.
6. **Dress it with our kit.** Our architecture, landmark, props and palette. Keep fixed props out of the fighting floor and the route centreline, as the reference does. Re-run the sightline captures afterwards; dressing is what usually breaks them.
7. **Compare side by side.** Open the reference frame and our capture together and answer two questions separately:
   - Structure: do the metrics, sightlines and the readable open floor match?
   - Distinctness: are plan, architecture, landmark, props and palette clearly ours?
8. **Report** the filled metric sheet, the differences made on purpose, anything left Open, and the captures.

## Checks that catch the usual misses

- A boss warning must fit on the court floor with room to step out of it on both sides at base walk speed.
- The home portal and the forward gate must be distinguishable at a glance and never share an approach line.
- From a court entrance the player can see the boss and the way onward.
- A second enemy group is visible while fighting the first.
- From the training station the player can see their pen and the way to the first field.
- Another player's pen is readable from the shared path.
- Ground warnings stay legible on the area's floor colour, including bright floors.

## Models

Build models for our own designs: Blender through its MCP server when available, Studio's `generate_mesh` or `generate_procedural_model`, or parts. Take proportions against the avatar and the job each object does from the footage; take nothing of its shape language, textures or markings. Keep the pet's identifying feature consistent across its portrait, follower, pen and casting models, as the [interface and art chapter](../../../reference-analysis/build/03-interface-and-restyle.md) describes.

Authored world lives in the place file; `code.project.json` syncs scripts without overwriting it. Save scratch captures under `D:\Roblox\SuperheroPets\`. Claude has a twin of this skill at `.claude/skills/world-build/`; apply edits to both.
