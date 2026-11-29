# Pet ability overhaul: session handoff

First written 29 November 2026 by the first coordinator; updated the same evening by the second, after Phase 1 closed. This folder lets a new session continue without the old chat. Read this page, then **only the chunk for the step you are on**. The ledger is the record of truth: [pet-ability-overhaul-ledger.md](../../pet-ability-overhaul-ledger.md).

**Goal of the whole overhaul:** every pet in the game has its reworked kit from the roster files, migrated, verified in Play at Full and Reduced Effects, and saved to the cloud place. That's 77 atlas species, plus the 8 paid and event pets once their bodies exist and the owner settles their status. Phase 2 proves the method on three pilots. Phase 3 locks it in writing. Phase 4 fans it out to every remaining pet. Phase 5 reconciles the whole roster and checks crowd performance.

## Kickoff prompt to paste into the new session

```text
You are the coordinator for the pet ability overhaul in Steal a Superhero Pet.
Work in the repository root.
The goal of the whole overhaul is that every pet in the game has its reworked
abilities: each species' kit from the roster files migrated, verified in Play at
Full and Reduced Effects, and saved to cloud place 80629123213061.
Phases 0 and 1 are done; the foundations are in the cloud with the switch off.
Read reference-analysis/build/production/pet-ability-overhaul/handoff/README.md and follow it.
Read only the chunk file for the step you are on; keep chat context small.
Use Bridge identity claude-ability-coordinator-1128 with the task string
"Coordinate the pet ability overhaul (phases 0-5): dispatch package workers, review evidence, keep the single species ledger"
and game_change=false (it was registered that way; any other value is rejected).
Start at the first unchecked step in the README: the owner's test grant, then the Phase 2 pilot.
Scratch goes under D:\Roblox\SuperheroPets\; if a write to D: fails, use C:\Roblox\SuperheroPets\ instead, never the checkout.
```

## Where things stand

- **Phase 0 (foundations): met.**
- **Phase 1 (integrate into cloud place 80629123213061): met on 29 November.** Each change was saved once, then recorded with the Bridge:

  | Package | Cloud version | Request |
  | --- | --- | --- |
  | 3, mesh kit | v200 | #395 |
  | 4, Niagara player | v201 | #413 |
  | 5, reaction | v203 | #419 |
  | 2, mechanics | v204 | #423 |
  | 1, Cast Director | v206 | #450 |
  | 7 part A, names and card art | v207 | #452 |

  The checkout matches the cloud for every file. The cumulative cloud Play check passed with the switch off. Details are in the ledger's gate row.
- **No species is migrated.** The `AbilityOverhaul` switch is absent in the cloud place, so live play is unchanged.
- **Rojo is off in the main cloud window** (owner decision, 29 November). Checkout writes do **not** reach the cloud. Every change goes in through the Bridge, then the identical files are written to the checkout.
- **No overhaul worker is running.** Every Phase 1 private window is closed. The package identities' Bridge tasks stay open, so don't call `finish_task` for them until Phase 5.

## Steps for the new session

- [x] **1. Confirm package 3 finished.** Confirmed 29 November: cloud v200, and the cloud scripts match the checkout.
- [x] **2. Integrate packages 4, 2, 5 and 1, one at a time.** Done: v201, v204, v203, v206.
- [x] **3. Integrate package 7 part A.** Done: v207. Part B, the per-species move names, ships with each species' kit.
- [x] **4. Run the cumulative cloud Play check with the switch off.** Passed at v207, and the Phase 1 gate is recorded in the ledger.
- [x] **5. Finish and integrate the owner's Studio test grant.** Done 29 November: cloud v209, request #483, with the scope gate and support slots. The owner asked for it. Chunk: [02-owner-test-grant.md](02-owner-test-grant.md). Until the pilots land, the grant uses the T00 fixture kit, so it is useful now.
- [x] **6. Tell the owner how to test.** Done 29 November. Original instruction: They press Play in Studio on the cloud place. Tell them what they will and won't see; chunk 2 has the wording.
- [ ] **7. Phase 2 pilot:** in progress 29 November. Three pilots are in Stage A, and the package 4 preload fix is in at v208. See the ledger's "Where it stands" section. S13 Haildrum, S50 Sevenbell and S02 Echowing, ending at the owner's approval gate. Chunk: [03-phase2-pilot.md](03-phase2-pilot.md).
- [ ] **8. Phase 3 and later.** Fold the pilot's corrections into the design, both skills and the ticket. Then run S35 from the written method alone, and fan out to every remaining pet. The phases and gates are in the [orchestrator prompt](../../pet-ability-overhaul-orchestrator-prompt.md) and the ledger.

Rules and traps that cost time in both sessions: [04-rules-and-gotchas.md](04-rules-and-gotchas.md). Skim it once before dispatching anyone.

## How the second session ran Phase 1 (reuse it for every integration)

- One fresh worker per package, briefed from `D:\Roblox\SuperheroPets\ability\coordinator\briefs\phase1-dispatch-1129.md`.
  - **Stage A:** prepare the plan, verify it privately and return.
  - **Stage B:** after the coordinator's "go", integrate, write the checkout, run a short cloud Play check and clean up.
- Every worker prepared at the same time. The cloud queue let only one package in at a time, and the coordinator checked each save before sending the next "go".
- The coordinator checked each save independently:
  - It fingerprinted the cloud Edit script with a read-only `execute_luau`, using an FNV-1a hash with CRLF normalised, and compared it against the checkout file.
  - It ran the cumulative check from `D:\Roblox\SuperheroPets\ability\coordinator\phase1-cumulative\` (`client_check.luau`, `server_check.luau`).

## Key files

| What | Where |
| --- | --- |
| Spec: design, laws, scale table, mechanics, archetypes | [pet-ability-overhaul.md](../../pet-ability-overhaul.md) |
| Coordinator assignment: phases, gates, ticket template | [pet-ability-overhaul-orchestrator-prompt.md](../../pet-ability-overhaul-orchestrator-prompt.md) |
| Seams between packages, as built | [foundation-interfaces.md](../foundation-interfaces.md) |
| Kits, 85 pets | [roster-1](../roster-1-might-and-motion.md) · [roster-2](../roster-2-mind-magic-and-reality.md) · [roster-3](../roster-3-energy-and-blasts.md) · [roster-4](../roster-4-creatures-craft-and-elements.md) · [roster-5](../roster-5-paid-and-event.md) |
| Ledger: packages, species, decisions, gates | [pet-ability-overhaul-ledger.md](../../pet-ability-overhaul-ledger.md) |
| Worker briefs, reusable | `D:\Roblox\SuperheroPets\ability\coordinator\briefs\`: `common.md`, `handover.md` (its item 6 on Rojo is out of date), `phase1.md`, `phase1-dispatch-1129.md`, `p1`–`p5`, `p7` |
| Each package's scratch, plan, logs and `PROGRESS.md` | `D:\Roblox\SuperheroPets\ability\<p1-castdirector, p2-mechanics, p3-meshkit, p4-niagara, p5-reaction, p7-recast>\` |
| Checkout backups taken before each Phase 1 write | `D:\Roblox\SuperheroPets\backup\pet-ability-overhaul-1128\<identity>\` |
| Pre-overhaul backup of `src/` | `D:\Roblox\SuperheroPets\backup\pet-ability-overhaul-1128\pre-phase0\` |

## Questions to ask the owner at the pilot gate, not before

1. **Footprint growth.** Package 2's audit compared holding damage with scaling it down.
   - Holding damage gives about +20% clear speed on an opening cast, +32% when kiting, and no change in close or boss fights.
   - Scaling damage down makes close fights about 18% slower and boss fights about 17% slower.

   The recommendation is to hold damage. Switching is one number, `Tempo.AreaCompensation`.
2. **Impact frames and world dimming:** should each be on by default? Each is behind an attribute switch and the Reduce flashes setting.
3. **Ultimate move-name banner:** on or off? It currently covers the caster at the default camera, so move it lower if it stays.
4. **Paid and event pets:** their rarity, coefficient, unlocks, and whether they are playable. Their kits are built to Tier 4.
5. **Avatar cast animation:** keep the universal avatar clip from cloud v221, or let each species' own avatar performance play over it?
