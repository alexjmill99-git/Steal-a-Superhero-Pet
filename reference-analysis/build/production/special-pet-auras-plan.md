# Special pet auras: implementation plan

Plan  /  29 November 2026  /  not started

How to build the auras designed in [special-pet-auras.md](special-pet-auras.md). The designs are approved by the owner. This plan covers the order of work, the files, the checks and the points where work stops for the owner. [Prompt for the build session](special-pet-auras-prompt.md)

## What exists today

| Piece | Where | Use |
| --- | --- | --- |
| Shop aura layer stack | [GearFx.luau](../../../src/client/controllers/GearFx.luau) | Port its layer builders to pet rigs |
| Pet passive (idle sprite and wake trail) | [PetPassives.luau](../../../src/client/controllers/PetPassives.luau), [PetPassiveCatalog.luau](../../../src/shared/Pets/PetPassiveCatalog.luau) | Keep the wake trail. Replace the idle sprite for the 65 pets |
| Where pets bind and step it | [PetController.luau](../../../src/client/controllers/PetController.luau) lines 158 and 539, [PetPassivePreview.luau](../../../src/client/ui/PetPassivePreview.luau) | Hook the new aura beside these calls |
| Niagara cosmetic pipeline | `tools/niagara/cosmetic_niagara.py`, `bake_cosmetics.py`, `cosmetic_contact.py`, `pack_cosmetics.py`, `tools/upload_cosmetics.js` | Copy the method for pet aura bakes |
| Noncolliding effect meshes | [MeshKit.luau](../../../src/shared/Vfx/MeshKit.luau), `world/art/VfxMeshKit` | Signature set pieces |
| Effect settings | [Settings.luau](../../../src/client/feedback/Settings.luau): `Quality()`, `Reduced()`, `ReduceFlashes()`, `SettingOthersCosmetics` | Detail levels and the beat's flash limit |

## New files

| File | Holds |
| --- | --- |
| `src/shared/Pets/PetAuraCatalog.luau` | One data entry per pet: tier, palette, anchors, families, orbiters, signature and beat names |
| `src/client/controllers/PetAura.luau` | `bind`, `step` and cleanup. Slot builders, sizing, detail levels, combat yield, pen limiter, beat scheduler |
| `src/client/controllers/PetAuraSignatures/<ID>.luau` | One module per pet: its signature builder and its beat. Owned by whoever builds that pet |
| `src/shared/PetAuraArt.luau` | Generated asset IDs |
| `tools/niagara/pet_auras/` | Niagara builder, bake, contact sheet, pack and upload scripts |
| `world/art/PetAuras/` | Packed sheets, manifest and upload receipts |

One module per pet keeps workers out of each other's files, as with the motion kinds.

## Phases

### Phase 0: checks before any building

In a private Studio duplicate. Nothing here needs art.

1. **Emitters on bones.** Parent a ParticleEmitter to a Bone on a rebuilt skinned rig (S01 or L05). Confirm it emits and follows the bone in Play. If it does not, use Attachments driven from the bones each frame.
2. **Freezing particles.** Set `ParticleEmitter.TimeScale` to 0 mid-flight and confirm particles hold, then resume. L18 Goldchirr and S31 Blueflash need it.
3. **Rig inventory.** For each of the 65 pets record: rig type (rebuilt skinned mesh or older block art), measured height, length and width, and the bones or sockets available for each slot the design names. Write it to `world/art/PetAuras/rig-inventory.json`.
4. **Frame rate baseline.** Ten pets in a pen with today's passives, desktop and a low-end mobile profile.

Result: a short findings note. A failed check changes the plan, so report it before going on.

### Phase 1: framework

1. Write `PetAuraCatalog` and `PetAura` with every slot in spec section 4.1 as a data-driven builder. Port the Ring, Under, Glow, Flames, Limbs, Front, Wisps, Accent, Comets and Light builders from GearFx.
2. Size everything from the measured rig (spec 4.4), including flyer ground projection and the giant rules.
3. Add detail levels, other-player rules, the pen limiter and the client particle cap (spec 4.6).
4. Add combat yield: reuse the passive's warning check and cast flag.
5. Add the beat scheduler with per-pet phase offsets and the Reduce Flashes limit.
6. Hook into PetController and PetPassivePreview. A pet with a catalog entry gets the new aura and loses the old idle sprite. Its wake trail stays. A pet without an entry is untouched.
7. Prove it with placeholder art on one pet: bind, step, yield and full cleanup (no instances left after despawn).

### Phase 2: shared art library

1. Build `tools/niagara/pet_auras/` on the cosmetic pipeline's method.
2. Author and bake the shared body and ground families from spec 4.5.
3. Review each on the contact sheet over grass, sand and a dark floor.

Only one session opens a given Unreal project at a time. Check the Bridge for another session using it first.

### Phase 3: canary, F01 Razorlynx

Build it completely: every slot, the three-stage beat, the silver variant, the low-health state, the entrance and Reduced Effects. Before building, pull reference frames of the source's aura and keep them with the captures.

**Stop for the owner.** Show a still and a Play recording beside an avatar wearing the Cosmic shop aura. Do not continue until it is approved. Integrate the framework and this pet into the cloud place after approval.

### Phase 4: proof set

Eight pets: the Three Tempests (L01, L02, L03) and one per lower tier (L04, S22, S35, S29, S55).

**Stop for the owner.** Show the Tempests in one shot at the same camera, and the tier ladder with labels hidden.

### Phase 5: the remaining 48 buildable pets

Fan out by pack so pack-mates are compared together.

- Sonnet workers, one pack each, working through its pets in sequence.
- Each pet is one catalog entry, one signature module and its custom bakes.
- Workers record stage verdicts with `gate.py` and status with `status.py`. They message the coordinator only for a failure, an owner decision or a change to a shared file.
- `PetAura.luau` and the shared families belong to the coordinator. A worker who needs a change there asks.
- S28 Inkwake and S53 Clearbell are being remodelled. Build them last.

Per-pet gate, all automatic:

| Check | Pass |
| --- | --- |
| Textures | Every sheet loads on the live emitters |
| Budget | Measured particles per second within the tier's budget |
| Cleanup | No aura instances after despawn, teleport or transfer |
| Yield | Aura at about 20% during a cast and near a warning |
| Reduced | Ground, Body and Signature still present |
| Lineup | The pet's grey silhouette sheet differs from its pack-mates' |

### Phase 6: whole-set checks and close

1. A full pen of ten and a crowded guardian fight, with frame rate against the Phase 0 baseline.
2. The shop Details stage and preview show the new aura.
3. The acceptance list in spec section 6.
4. A register of every pet: passed, open or blocked.

**Stop for the owner** with the stills and recordings.

## Integration

Each change goes into the cloud place (80629123213061) through the Bridge: develop in a private duplicate, `request_cloud_turn` with baseline, desired value and behavior check, then `integrate_cloud_change`. Write the same files to the checkout straight after the save, because the main window's Rojo is off.

Order:

1. Framework with an empty catalog. It does nothing until a pet has an entry.
2. F01 after the owner approves it.
3. The proof set after its review.
4. Packs as each one passes its gates. Ask the owner whether the batch rule (integrate on gates, review after) applies here, or whether each pack waits for review.

## Blocked or separate

- **P01, P02 and E01 to E06** have no body and no approved rarity. Their designs are ready. Build them when the bodies exist.
- **Movement trails** stay on the old system. Upgrading them is separate work.
- **Card art** showing the aura is not in this plan.

## Risks

| Risk | What to do |
| --- | --- |
| Emitters do not follow bones | Phase 0 finds it. Fall back to driven Attachments |
| Rigs change under the work as pets are rebuilt | Anchor by socket name from the rig inventory. Recheck a pet when its rig changes |
| Frame rate in a full pen | The pen limiter and client cap. Measure in Phase 6, and earlier if the canary is heavy |
| Auras drift toward looking alike | The lineup gate per pet and the owner's review of each stop |
| Source likeness is off | Reference frames pulled per source before building the headline four |
