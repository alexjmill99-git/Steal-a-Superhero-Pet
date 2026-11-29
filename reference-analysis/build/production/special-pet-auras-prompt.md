# Implementation prompt · Special pet auras

Copy the brief below into a new build session for **Steal a Superhero Pet**, in the checkout that contains this file.

## Build assignment

Build the ambient auras for the special pets in **Steal a Superhero Pet**. Follow the current `AGENTS.md` throughout.

Read these two files in `reference-analysis/build/production/` before anything else:

- **special-pet-auras.md** is the design. It lists the 65 pets, defines the layer framework and tiers (sections 4.1 to 4.7), and gives each pet's aura in section 7. The owner has approved these designs. Build what they say.
- **special-pet-auras-plan.md** is the order of work, the files to create, the per-pet checks and the points where you stop for the owner.

The goal: every special pet has its own aura at the quality of the shop auras in `src/client/controllers/GearFx.luau`, sized to the pet. Rarer pets are visibly more spectacular. No two pets look like the same effect in a different colour. Paid pets must read as their source character: someone who knows the source should name it from the aura alone.

Work in this order. Do not skip ahead.

1. **Phase 0, checks.** In a private Studio duplicate, confirm that a ParticleEmitter parented to a rig Bone follows it, and that `ParticleEmitter.TimeScale = 0` freezes particles. Record each of the 65 pets' rig type, size and available sockets. Take a frame rate baseline. If either check fails, tell me before continuing, because it changes the plan.

2. **Phase 1, framework.** Create `PetAuraCatalog`, `PetAura` and the `PetAuraSignatures` folder as the plan describes. Port the shop aura's layer builders to pet rigs. Hook in beside the existing `PetPassives` calls in `PetController.luau` and `PetPassivePreview.luau`. A pet with a catalog entry gets the new aura in place of the old idle sprite and keeps its wake trail. A pet without one is untouched.

3. **Phase 2, shared art.** Build the shared body and ground families in Unreal Niagara, using the cosmetic pipeline's method (`tools/niagara/cosmetic_niagara.py` and the bake, contact, pack and upload scripts). Niagara is mandatory for every baked element. A procedural placeholder does not count as done.

4. **Phase 3, canary.** Build **F01 Razorlynx** completely, including its three-stage beat, silver variant, low-health state, entrance and Reduced Effects. Pull reference frames of the source's aura first and keep them with your captures. Then **stop and show me** a still and a Play recording beside an avatar wearing the Cosmic shop aura. Wait for my approval.

5. **Phase 4, proof set.** Build L01, L02, L03, L04, S22, S35, S29 and S55. **Stop and show me** the Three Tempests in one shot, and the tier ladder with labels hidden.

6. **Phase 5, the rest.** Fan out by pack with Sonnet workers, one pack each. Each pet is one catalog entry, one signature module and its own bakes. Run the plan's per-pet gate on every pet. Build S28 and S53 last. The eight P and E pets have no body yet: leave them and list them as blocked.

7. **Phase 6, close.** Check a full pen and a crowded guardian fight against the baseline, update the shop preview, and run the acceptance list in the design's section 6. **Stop and show me** the stills, recordings and a register of every pet as passed, open or blocked.

Rules that apply the whole way:

- **Readability.** The pet's face and silhouette stay clear. Drop the aura to about 20% during a cast and near any enemy warning. No camera shake, no full-screen flash.
- **Detail levels.** Reduced Effects cuts particle rates and never removes Ground, Body or Signature. Keep to each tier's particle budget and the client cap.
- **Cleanup.** Nothing is left behind after despawn, teleport, unequip or transfer.
- **Studio.** Begin an Agent Bridge task and claim your files. Test in a private duplicate under `D:\Roblox\SuperheroPets\`. Integrate each approved change into the cloud place, **80629123213061**, through `request_cloud_turn` and `integrate_cloud_change`, then write the same files to the checkout. Close your duplicates without saving when you finish.
- **Scratch files** go under `D:\Roblox\SuperheroPets\`, not in the repository.
- **Honest reporting.** Say what you measured and what you did not. If a design cannot be built as written, tell me what blocks it and what you propose, and do not quietly simplify it.

Before integrating packs in Phase 5, ask me whether each pack waits for my review or goes in once it passes its gates.
