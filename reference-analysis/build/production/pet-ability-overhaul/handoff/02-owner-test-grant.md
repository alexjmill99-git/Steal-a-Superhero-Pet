# Chunk 2: the owner's Studio test grant

**Owner request, 29 November:** "make me spawn with all the pets that have the new abilities". The owner wants to test it themselves.

**Status at handoff:** package 2's first worker started `TestGrant.luau` in its private tree, and a usage limit stopped it mid-file. That private window (`c12urlih`) is now closed. Package 2's mechanics went into the cloud at v204 without the grant, so the grant is its own scoped integration.

**To continue:**
1. Start a fresh worker as `claude-ability-p2-mechanics-1128` with `briefs\handover.md`, `briefs\phase1-dispatch-1129.md` (for the integration and report method) and this chunk.
2. The worker first reads `D:\Roblox\SuperheroPets\ability\p2-mechanics\PROGRESS.md` and finds the partial `TestGrant.luau` in the `agent-tests\claude-ability-p2-mechanics-1128-*\source` trees.
3. Its `open_private_test` builds a fresh private copy.
4. Its new file is `TestGrant.luau`, plus a one-line start call in `AbilityMechanics/init.luau`. The cloud baseline for that init is the v204 text (fnv1a 974a6c78, CRLF normalised).

## Requirements (the spec given to the worker)

1. **Studio only.** It runs only when `RunService:IsStudio()` is true (the owner pressing Play in Studio on the cloud place), never on live servers. The ReplicatedStorage attribute `AbilityTestGrant = false` turns it off.
2. **On each join in Studio:**
   - Set ReplicatedStorage `AbilityOverhaul = true` for that session.
   - Give the player every species `AbilityKits.IsMigrated` reports, owned at max level and filling the primary and support slots (up to five), through the normal role path so they spawn equipped as followers.
   - The pilots (S13, S50, S02) must appear automatically once their kits land.
3. **While no real species is migrated, fall back to the T00 fixture kit.** The avatar's manual casts and the equipped pets' autonomous casts use T00 on top of the profile's existing pets. If the profile has none, give a session-only Echowing to carry it.
4. **Never write saved player data.** Studio Play on the cloud place can reach the real DataStores. Make the grant session-only, and prove it by reading the saved profile value before and after a Play session, read-only. If this can't be guaranteed, stop and report.
5. **Location:** `src/server/managers/AbilityMechanics/TestGrant.luau`, started from AbilityMechanics' init, so no shared entry file changes. Print one Output line on grant: what was given and how to turn it off.
6. **Test** in a private copy with every package tree copied in. Capture a short owner-view video: spawn, a manual E and Q, and a pet cast.

## Integrate and tell the owner

- Integrate after chunk 1, as one more scoped cloud change by package 2's identity.
- **Tell the owner what they'll see now:** camera punch, impact frames, shockwave rings, ground cracks and floor-coloured debris, enemies launched, pulled, frozen and staggered, dashes and leaps, and combo strings.
- **Tell them what they won't see yet:** any designed pet signature move or hero shape (for example Sevenbell's hammer). Those arrive with each species' kit in Phase 2.
