# Chunk 1: Phase 1, integrate the foundations into the cloud place

**Gate:** packages 1–5 integrated one at a time. Existing abilities still work in the cloud place with the new systems present and the switch off.

**Method:** `D:\Roblox\SuperheroPets\ability\coordinator\briefs\phase1.md`, revised 29 November for Rojo off. In short:
- `request_cloud_turn`, where each target's `after` comes from the worker's private tree;
- `integrate_cloud_change`;
- then write the identical files to the checkout;
- then a short cloud Play check.

**Dispatch:** one worker per package. Its brief is `phase1.md`, plus that package's row below and its `PROGRESS.md`. Reuse the package's Bridge identity. A worker can't be resumed from the old session, so start a fresh one with `briefs\handover.md`. Keep version notes in plain words; a note with IDs failed text moderation once.

## Order and what each package carries

| # | Package and Bridge identity | Patch | Mapped files | Shared files | Notes |
| --- | --- | --- | --- | --- | --- |
| 3 | Mesh kit · `claude-ability-p3-meshkit-1128` | `p3-meshkit\patch\p3-meshkit-mapped-src.patch` | new `src/shared/Vfx/MeshKit.luau`, new `src/client/controllers/VfxMeshPool.luau` | none | **Done: cloud v200** (request #395, recorded with the Bridge under pass #399). The checkout matches, and the cloud check passed. The meshes load in cloud Play: 106/106. |
| 4 | Niagara player · `claude-ability-p4-niagara-1128` | `p4-niagara\patch\mapped-src.patch` | new `src/client/controllers/AbilityFlipbookPlayer.luau`, new `src/shared/Vfx/AbilityLibrary.luau` | none (the `Vfx` folder now exists in the cloud) | 87 sheets are already uploaded and Approved (`world/art/AbilityLib/sheets-receipts.json`). |
| 2 | Mechanics · `claude-ability-p2-mechanics-1128` | `p2-mechanics\patch\p2-mechanics.patch` (+`tree\`, `FILES.txt`) | new `src/server/managers/AbilityMechanics/` (init, CasterMovement, Combos, Footprints, Hooks, Tempo, Verbs), `src/shared/Pets/AbilityEvents.luau`, `FootprintTokens.luau`, `AbilityKits/init.luau`, `AbilityKits/T00.luau` | **`PetCombatManager.luau`, `EnemyService.luau`** (additive) | The highest-risk server change. The play check must show Echowing, Springback and S04 casts resolving with the switch off. The test grant (chunk 2) is a separate, later integration. |
| 5 | Reaction · `claude-ability-p5-reaction-1128` | `p5-reaction\patch\p5-reaction.patch` (+`tree\`) | new `src/client/controllers/GroundReaction.luau`, `EnemyReaction.luau` | **`EnemyAnimator.luau`, `EnemyPlates.luau`** (gated hooks) | Re-check the enemy files against the 28 November baselines first; other sessions edit enemies. |
| 1 | Cast Director · `claude-ability-p1-castdirector-1128` | `p1-castdirector\patch\p1-castdirector.patch` (+`files\`) | new `src/client/controllers/CastDirector.luau` (3,607 lines) | **`EchowingEffects.luau`** (mixed CRLF and LF), **`GroundStarterEffects.luau`** (CRLF), **`RosterPetEffects.luau`**, **`src/client/feedback/Settings.luau`** | Apply hunks; don't copy whole files. Migrated events go to the Director only; legacy draws and prediction are skipped. |
| 7A | Recast part A · `claude-ability-p7-recast-1128` | `p7-recast\v2\patch\split\A-names-powers-card-art.patch` | `Names.luau`, `PaidShop.luau`, `PetCard.luau` (title fit), `PetCardAbilityTextures.luau` (pages 99876782351721, 119189204003943, 82492133872422, 113195238976553), the `Power =` lines in `RosterCombatMoves.luau` and `ExtendedRosterCombatMoves.luau`, the names in `world-one-balance.json` | all of them are shared data or UI | Also apply the scoped attribute edit in `v2\patch\cloud-attribute-edits.json`: FeaturedStand `OfferTitle` "Vortexlynx" → "Razorlynx". Never write `world/WorldReview.rbxmx`. Confirm how `world-one-balance.json` reaches the game before integrating. Part B, the per-species move names in `split\B-moves\<ID>.patch`, ships with each species' kit (`git -c core.autocrlf=false apply --unidiff-zero`). |

All patch paths are relative to `D:\Roblox\SuperheroPets\ability\`.

## After the last one

- **Cumulative cloud Play check** with the switch absent:
  - Echowing basic, Springback E and one roster pet's E resolve.
  - Enemy plates are unchanged.
  - The console shows no new errors.
- Record each saved version in the ledger's package rows and mark the Phase 1 gate.
- Then do chunk 2 (the test grant).
