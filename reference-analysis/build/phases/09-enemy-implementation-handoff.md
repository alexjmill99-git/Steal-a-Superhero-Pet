# Implement the World 1 enemy roster

**Assignment for the implementing agent.** Build the enemy roster for all ten World 1 zones using dressed Roblox avatar rigs. Start with six ordinary mob looks and four guardians in the existing four-region map, populated with 47 ordinary actors and four guardians. Make them notice, pursue and fight player avatars, take hits from the player and equipped pet, pay out the correct reward once, and respawn. Build the overhead UI for each actor from the measured frames. Apply the owner's sizing and viewing-distance rule to every world-space UI role, including existing signs and transient effects. Deliver the working place and code, paired reference/Play evidence and a short record of the checks below.

Use the **wardrobe** sheet for the body, clothing, accessories and attack silhouette. The **nameplate** sheet gives the recorded paint bounds and starting Studio dimensions. The **world UI** sheet covers the rest of the map. The four-region slice is the first milestone. The production ledger requires ten distinct playable guardian clears. Slots 5–7 have on-camera enemies. Slots 8–10 have index names and an outstanding capture request. [Wardrobe and pose sheets](08-enemy-rig-buildouts.md) · [Nameplate measurements](10-enemy-ui-measurements.md) · [All world UI distances](03-ui-work-orders.md#world-ui-distance-and-sizing) · [World 1 production ledger](../production/world-one-content-ledger.md)

## 1. Establish the starting place and source of truth

1. Read the project instructions. Call `list_roblox_studios`, select the existing Superhero Pets project and pass that `studio_id` to every edit, test and capture. If closed, open the existing place once. Use the script-only Rojo project when syncing code into the authored world. Store scratch exports, captures and frame pairs under `D:\Roblox\SuperheroPets\`. [Project instructions](../../../AGENTS.md) · [Script sync](../../../code.project.json)
2. In Edit, locate `Workspace.WorldReview.Regions`, the three named pockets per field, each `EncounterPopulation`, the court's `EncounterPreview`, coffer, return beacon and onward gate. Record each existing actor’s name, pocket, floor point and facing before replacing it. Use actual scene transforms. The current Yard court entrance is at Z 470 and its guardian mark at Z 529.4. [Current route and court measurements](01-world-review.md)
3. Run the existing Yard once. Draw a worker, hit it with Echowing, take a warning and clear the Custodian. Capture the live nameplate and register which scripts currently own targeting, HP, rewards and preview visibility. The checked-in Yard presently binds a single descendant mesh, uses it as the hull sizing reference, sets a pixel-sized overhead plate and hides only that mesh on defeat. These are the specific points to replace. [Yard encounter](../../../src/server/managers/YardEncounters.luau) · [Combat calls into the Yard](../../../src/server/managers/PetCombatManager.luau) · [Preview toggles](../../../world/CourtPreview.client.luau)

## 2. Build and save the ten templates

1. Create a reusable stock block rig in Studio. **R6 is the proposed production default.** Keep its standard `HumanoidRootPart`, joints and named body parts. Put an `Animator` under its `Humanoid`. Set `Humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None` and `HealthDisplayType = AlwaysOff` so the custom nameplate is the single visible display. Keep hit resolution, placement and damage ownership in the encounter service.
2. Finish one Pusher at about five studs tall. Apply its face, shirt, pants and cuff accessories, attach each rigid piece to the limb carrying it, and set cosmetic handles noncollidable, nonqueryable, nontouching and massless. Place named attachments for the plate above the costume, the cast at the lead hand or tool, and the ground effect on the centerline between the feet. Verify face direction along local −Z with one forward cast. Ground warnings use the locked floor position even when an animation lifts a foot.
3. Make Sweeper and Charger from that template. Build the Scout, Salvager and Acolyte by swapping the clothing and rigid accessories. Build the four guardians by scaling the stock body first, then fitting the larger costumes. Measure sole-to-top height and shoulder width in neutral pose against a five-stud ruler. Recheck bounds after scaling. The [wardrobe sheet](08-enemy-rig-buildouts.md) specifies the ten looks and dimensions. Keep the query hull fitted to the body, clear of back rods, crowns, horns and weapons.
4. Save the authoritative templates as named, source-controlled Roblox models and map them into a server-owned template folder in the project's normal build/sync path. Spawn one clone per recorded pocket slot. Replace the old static figure in each slot and update the world generator’s figure path or spawn-marker output so a clean world rebuild cannot reintroduce duplicates. Preserve the recognizable slot path and the court reward placement. Confirm the place can reopen and regenerate the same lineup. [Current figure generator](../../../tools/world_figures.py) · [World model](../../../world/WorldReview.rbxmx)
5. Create shared idle, run, notice, hit, recovery and K.O. clips. Make the attack-specific lead-in, release pose and follow-through from the wardrobe sheet. In R6 the arm swings from the shoulder. Move the torso and the whole arm to present the cuff, shoulder, spade or blade. Put release markers on the clips for local sound and VFX. Drive the damage instant from the server attack clock. An interrupted or late animation must never apply a second hit. Verify the animations load under the experience owner and in a second client.

## 3. Register the roster and wire the server encounter

Implement the [full mob and guardian ability work order](11-mob-and-boss-abilities.md). It contains every move's footprint, targeting, wind-up, damage, recovery, rig pose, effect, dodge and rotation, including provisional kits for the three unfilmed slots. Use its per-move hit, miss and cancellation checks alongside the route tests below.

| Region | Ordinary type and occupants per pocket | Level / max HP by pocket | Guardian, level / max HP |
| --- | --- | --- | --- |
| Calibration Yard | Mix Pusher, Sweeper and Charger in each of 3 / 3 / 4 | 1 / 12 in all three | Yard Custodian, 5 / 150 |
| Relay Grove | Relay Scout, 4 / 4 / 4 | 10 / 268, 12 / 343, 14 / 440 | Relay Marshal, 18 / 4,500 |
| Sunwell Basin | Dune Salvager, 4 / 4 / 4 | 25 / 1,940, 28 / 2,940, 31 / 4,450 | Sunwell Regent, 35 / 46,500 |
| Rime Array | Rime Acolyte, 4 / 4 / 5 | 45 / 31,300, 50 / 62,900, 54 / 110,000 | Rime Astronomer, 60 / 1,520,000 |

Use the existing [field and guardian attack tables](../02-world-combat-and-content.md) for speeds, aggro/leash, shape dimensions, warning locks, cooldowns, damage and respawn. Grove’s last pocket and Basin’s middle pocket use proposed interpolations. Store the values once, keyed by region, pocket and actor type. Include the wardrobe template key, level, max HP, attacks, spawn anchor, reward key and plate dimensions/cutoff. Several slots have the same display name. Identify a life by its stable zone/pocket/slot ID plus a monotonically increasing spawn generation.

1. Convert the Yard vertical slice first. Resolve the rig root and a dedicated `EnemyQueryHull` by name. Keep one movement owner. For the existing scripted movement, pivot from the rig root with an explicit hull-to-root offset and move the jointed assembly together. Remove the old import-specific half-turn and the first-mesh dependency. Verify the visuals, query hull, lane axis and movement all point the same way. Publish the `BatEnemy` tag and existing ID, generation, HP and defeated attributes only when a complete actor is registered. Preserve the input/output contracts used by bat auto-targeting and damage. [Shared targeting](../../../src/shared/BatTargeting.luau) · [Client candidate lookup](../../../src/client/controllers/BatCombatController.luau)
2. Complete the cycle **Idle → Notice → Chase → Wind-up → Impact → Recover**. Notice acquires a living avatar in the field or court. During wind-up, stop or pose the caster, lock the attack direction or target ground point at the configured time and show the floor warning to affected players. At impact, test the server shape once per eligible avatar. Clear the warning, recover and choose again. Limit a pocket to two concurrent damaging wind-ups. Leashing, an empty region, defeat or a changed generation cancels pending damage. Pets contribute to their owner and visually evade. Incoming enemy damage applies to avatars.
3. Verify each attack family before populating the route. Yard uses jab, close sweep and short charge. Grove adds a periodic disc to its swing, Basin a sweep lane and occasional disc, Array a lunge and targeted ground mark. For guardians, demonstrate the Custodian’s lead arm and disc, the Marshal’s lane/flash/disc, the Regent’s three marked eruptions and the Astronomer’s pulse/lane/disc. Resolve each cast with its documented per-avatar hit limit. Preserve readable lateral escape space and the distinct neutral foot ring. [Attack sequences and damage fixtures](../02-world-combat-and-content.md)
4. Generalize the Yard registry and zone resolution for the remaining regions. `PetCombatManager` currently routes a position to the Yard or Practice. Update that caller, candidate filtering, zone-generation snapshots, broadcast recipients, preview gate and reward dispatch together. Keep Practice usable at home. An actor streamed out of one client may still be active on the server. Remove stale local targets on stream-out and rebuild presentation from the current generation on stream-in. Run two regions at once to catch cross-zone selection and unexpected resets.
5. Apply accepted damage, clamp the amount actually removed, and publish HP and contribution changes once. Include enemy ID, generation, current/max HP and the accepted hit amount in the relevant presentation data. On the finishing hit, disable query/target eligibility immediately, cancel scheduled damage, play the final hit and grounded K.O., then hide the entire costume and live plate. Preserve original transparencies on respawn, including the invisible root and intentional translucent glass. A fresh life starts full, with cleared hit counters and warning state.
6. Connect real payouts. `PetRoleManager.AwardYardPack` currently increments a prototype pack balance directly for field and guardian wins. Route the release encounter through the documented participation and extraction rules. Ordinary kills pay cash and Power. A boss grants eligible contributors cash/Power, personal gate/return clearance and a pack reservation if space permits. The chest reveals the reserved wrapper, and home return banks revealed wrappers. Key grants by encounter generation and player, deduplicate retries and preserve earlier chest claims across respawn. Handle a full bag, contributor leaving, avatar death and walking home. Persist clears by distinct guardian ID. Rime records 4/10 and opens the fifth region. Use the ten-zone production ledger for completion and the first four payout rows as tuning fixtures. [Current reward entry point](../../../src/server/managers/PetRoleManager.luau) · [Payouts and cargo](../01-progression-and-collection.md#encounter-payouts-and-extraction) · [Production encounter sequence](../production/04-encounters-bosses-and-cargo.md)

## 4. Assemble the live overhead UI

Build **one parameterized plate**, shared across mobs, and a guardian variant using the same layout and an inline crest. The [source measurement table](10-enemy-ui-measurements.md) gives the width, height and max distance for every launch actor. Bake clothing and cosmetic art separately. Keep names, levels, fill, digits, tallies and timer text live.

```text
Rig
  Head / NameplateAnchor (Attachment at the bottom center of the plate)
    EnemyPlate (BillboardGui, world units)
      TitleRow       optional crest + display name + level
      HealthTrack    rounded outer rim, dark empty track and left-origin fill
      HealthReading  centered current / maximum over the entire track
    Notice           transient exclamation, independently positioned
    HitTally         hit count over cumulative damage, at the track's right
  HumanoidRootPart / GroundFX
Court marker
  RespawnPlate       guardian identity, remaining time and slim progress track
```

For a concrete first Pusher, initialize the physical root as below. Use the same constructor for the other nine entries. Position the attachment once from the dressed bounds so its world point is the bottom center of the track just above the costume. Scale text and children inside the root. This gives a modeler a known first frame to compare before adding effects.

```lua
local trackWidth = 4.55
local trackHeight = 0.68
local titleHeight = trackWidth * 0.14
local gap = trackWidth * 0.012
local boardHeight = trackHeight + gap + titleHeight

local board = Instance.new("BillboardGui")
board.Adornee = nameplateAnchor
board.Size = UDim2.fromScale(trackWidth * 1.2, boardHeight)
board.SizeOffset = Vector2.new(0, 0.5)
board.MaxDistance = 52
board.AlwaysOnTop = false
board.LightInfluence = 0
board.Parent = nameplateAnchor

title.Size = UDim2.fromScale(1, titleHeight / boardHeight)
track.AnchorPoint = Vector2.new(0.5, 1)
track.Position = UDim2.fromScale(0.5, 1)
track.Size = UDim2.fromScale(1 / 1.2, trackHeight / boardHeight)
```

Here `title` and `track` are children of `board`. Parent the full-width HP reading above the track fill, assign appropriate Z indices, and give the fill a shared capsule mask or equivalent rounded construction that also renders an empty and near-empty bar correctly. Disable the old preview billboard and native Humanoid labels. Default to occluded world rendering. Give Notice and HitTally the same stud-based sizing and an appropriate finite cap, including if they are separate billboards. [Billboard anchoring and physical size](https://create.roblox.com/docs/reference/engine/classes/BillboardGui)

Bind the title and maximum on spawn, the fill and digits on authoritative HP change, the temporary alert on notice, and the right-side tally on accepted hits. Use compact K/M/B/T text for each operand and retain the underlying numeric value for the fill. The existing HUD formatter in `HudFixtures.short` is a starting point for shared formatting. Test 12/12, 5/12, 924/46.5K, 1.51M/1.52M and a T-scale value. Clear the tally on expiry, defeat, despawn and new generation. Dispatch one crit or hit visual per accepted hit, including joint player/pet casts. Use the server's encounter clock for cooldown and respawn displays. [Current HUD number formatter](../../../src/client/ui/HudFixtures.luau) · [Recorded combat states](10-enemy-ui-measurements.md#anatomy-of-one-plate)

## 5. Apply the rule to the rest of the world

Walk the [world UI inventory and distance table](03-ui-work-orders.md#world-ui-distance-and-sizing) in the same implementation. Fix runtime constructors, authored templates, exporter defaults and already-placed instances. Enumerate world billboards and surface GUIs in both Workspace and PlayerGui, including disabled, pooled and dynamically cloned instances. Inspect the projected tutorial marker, default character labels and custom prompt artwork separately. Give each world label physical dimensions and a finite range suited to its object. Keep prompt interaction reach independent of visual distance. Regenerate or patch the actual world used by Studio, rejoin and prove the settings survive a second build and session.

## 6. Extend the commissioning pass through the tenth guardian

Create ten stable region and guardian IDs together. Use the first four courts to prove the registry, shared plate and personal first-clear counter, then reuse them for each subsequent slot. Extend from the physical Rime exit. Preserve the ability to backtrack to a previously cleared court, take its new chest and bank. Use the original-art proposals below for a first wardrobe pass and the [ten-zone ledger](../production/world-one-content-ledger.md) for each unlock, payout test and open reference question.

| Slot | Build the ordinary outfit and guardian on stock rigs | Reference and proof before closing the slot |
| --- | --- | --- |
| 5 · Volcano | For the Magma Imp counterpart, dress the base in dark furnace cloth with broad copper heat seams and two short ceramic helmet vents. For the Infernus counterpart, enlarge the rig, widen the shoulder line with a dark heat shield and repeat the hot seams on the arms and legs. Keep red floor lanes clear against the outfit. | Fresh 19:06, 20:41.5 and 25:46–25:54. Exercise Lv75/80/85 mob tiers, a Lv95 guardian with 203M HP, the first 5/10 clear, chest, onward gate and shrine-unlock cue. |
| 6 · Toxic Wasteland | For the Toxic Scavenger counterpart, fit a bright protective suit with graphite bands, a solid respirator and dark face opening. Give the Vespertilio counterpart a larger charcoal hood and broad filter housings at the shoulders. A small contrasting chest fitting should hold the center against the green gate. | Fresh 26:56–27:18 and 35:03–36:52. Demonstrate a visible field group, guardian Lv140 / 109B, retreat, rematch and first 6/10. Repeat the win and verify the distinct-clear count stays six. |
| 7 · Thunder Peaks | For the Valkyrie counterpart, use a dark uniform with bright cuff edges and a blue insulated cap. Give the Aureus counterpart a gold visor and two pale conductor fins at head height. Test both under the lightning flash with floor marks active. | Fresh 38:29.8, 38:46.5 and 39:19–39:30. Render the T-scale readings for both roles and test a Lv195 / 238T guardian. A successful source clear and next-zone entry remain open. |
| 8 · Formidulosus | Reserve a separate mob wardrobe entry, guardian template, encounter profile, plate anchor and destination for slot eight. Use an explicitly labeled stock-rig fixture to exercise the interfaces. | Start after the seventh clear. Capture the field title and ordinary nameplates, the boss’s HP/tells, K.O., reward and 8/10 before finalizing appearance or gameplay values. |
| 9 · Astra | Give the ninth field and guardian independent spawn IDs, costume entries and UI bindings. Repeat the full clothing, pose and measured-plate pass using this zone’s own footage when supplied. | Start at 8/10. Capture a full pocket, a damaged target, the guardian before and after a hit, exits and the 9/10 result. |
| 10 · Empyreus | Reserve the final mob family, court, guardian and its reward/return and onward anchors. Use the same rig and plate interfaces for the production models. Place the final objective where it can be read with the ordinary UI cutoff in force. | Start at 9/10. Capture the final field and boss, live/defeated UI, 10/10, the actual departure action and first World 2 screen. Verify the persistent distinct clears after a rejoin. |

For each new field start with a track about 0.9 dressed mob heights wide, or 0.7 dressed guardian heights, and remeasure at matched depth. Start field cutoffs at 60 studs. For a new guardian, measure camera-to-anchor distance at the intended court entrance and start the cutoff one short approach step beyond it. Set and save the resulting **numeric** limit in the per-zone definition. Verify only the intended court can see it. Use the later-region native crop table for visual calibration and keep missing source measurements open. [Later nameplates](10-enemy-ui-measurements.md#later-recorded-enemies) · [Capture request beyond Thunder Peaks](../../parity/open-questions.md#enemy-outfits-beyond-thunder-peaks)

## 7. Test and deliver

| Play test | Passing result and evidence to retain |
| --- | --- |
| Cold load, reload and population | In the first four regions count exactly 10 + 12 + 12 + 13 ordinary slots and one guardian per court. Across ten regions check each field's commissioned count and ten independent guardian lives. Confirm one body, one query hull and one live plate per active life, with one reward grant per eligible recipient and generation. |
| Each outfit and plate | Capture the first ten actor looks at their wardrobe frame’s pitch, body height and occupancy. Repeat for each later field family and guardian as it is commissioned. Pair native Play and native reference. Record source and Studio track W/H in pixels, visible body height, track/body ratio, clearance above head, title height, current/max HP, camera FOV and viewport. Aim within 10% of measured proportions at matched scale, allowing ±2 px on small paint bounds. Keep the failed shot, fix the cause and retake it. |
| Distance and occlusion | For every world UI role test two in-range camera distances, cutoff minus/plus one stud and re-entry. Measure the plate and its object on the same ray. With camera depth doubled and fixed FOV both shrink together. Verify a wall hides the label, a far pocket stays quiet and returning to range shows current state. Check a valid close prompt remains usable with normal zoom. |
| Combat sequence | Record an idle pocket, notice, approach, posed wind-up, impact, partial HP, multi-target hit, K.O. and respawn. Show the floor edge through snow/ice, one mob’s 5/12 bar, four pursuing plates and a tally moving with its own target. Use an uncluttered boss approach and a second shot with pet casts, alerts and carried cargo. |
| Ability coverage | Deliver the [51-move test log](11-mob-and-boss-abilities.md#prove-every-move) covering 21 ordinary moves and 30 guardian moves. Exercise two complete rotations for every actor, including slot-specific ring holes, safe gaps, multi-beat hit caps, interruption and a second avatar. Keep fixture results for the last three regions marked as prototype evidence. |
| Gameplay and rewards | Clear each court through normal play, bank and repeat a clear. On two clients, compare contributor with spectator, both contributing, a full bag, a respawn while a chest is unclaimed and death while carrying. Verify actual ledger deltas, personal gate/return state and expiry of stale casts. Check 4/10 at Rime, test 10 distinct clears through the full release route, then rejoin. Repeat wins can grant eligible rewards while preserving the distinct-clear count. [Gameplay review fixtures](07-gameplay-review.md) · [Full-route conditions](../production/world-one-content-ledger.md) |
| Receiving screens and cleanup | Repeat in an ultrawide viewport, at 16:9 and on phone landscape. Show the live target, warning edge, HUD and ability buttons in one uncropped frame. At full population observe part/GUI counts before repeated kills and after respawn. Remove test-only fixtures from the normal entry path. |

Return the changed implementation paths, the saved project/place revision, roster and world UI audit, paired images and a short Pass/Fail/Open record. State which device sizes and multiplayer cases actually ran. The footage establishes appearance and relative sizing. Exact source distances and unrecorded later uniforms stay open. The owner decides visual acceptance.
