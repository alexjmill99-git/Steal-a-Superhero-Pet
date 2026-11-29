# G4a · Earnings, the training lift, upgrades and vendors

This slice makes the home economy playable end to end: Power and cash income with their multipliers, the lift and its upgrade board on every plot, the six permanent upgrades, the Trails, Auras and Supply counters (fourteen trails, fourteen auras, three tonics), normal rebirth, Robux shortcuts on every surface that shows one, and gifting. Every tuned number lives in [`src/shared/Progression.luau`](../../../src/shared/Progression.luau) with a `ref:`, `derived:` or `proposal:` tag. The server charges from that module and the board, panels and HUD quote from it. Trail and aura visuals and every shop card are rendered from Niagara Systems.

Recordings: Fresh = GameReferenceFresh.mp4, A = BaseGameReference.mp4, B = GameReference2.mp4. Names are this game's own: the reference's White, Lime, Sky, Bubblegum, Frost, Toxic and Sunset trails are our Chalk, Fern, Tide, Taffy, Glacier, Venom and Dusk Ribbons. Its Glow, Windy, Cold, Emerald, Lightning, Golden and Magma auras are our Spark, Gust, Rime, Jade, Volt, Gilt and Cinder Orbits.

## Parity sheet

| Claim | Reference | Ours | Status |
| --- | --- | --- | --- |
| New profile | Fresh 00:49: $100, 0 Power, L1 0/100, 100 HP | Same | Observed |
| Lift pulse | Fresh 00:56: +5 at tier 1, four pulses a second, L2 at 120 Power after about six seconds | Tier 1 = 5 × Power multiplier, 0.25 s pulse, whole Power per pulse with the fraction carried | Observed (gain), proposal (cadence) |
| Lift prices | $250, $315, $397 (Fresh 03:17–03:21). $20.2K–$40.4K at 20–23 (B). $204K at 30, $1.29M at 38 (Fresh) | `round(250 × 1.26^(tier−1))`, top tier 40 | Derived, proposal cap |
| Lift gain above tier 1 | B: +172/+173 at 20 rising to +416/+417 at 23 under unknown boosts | build/01 curve: 5.2 at 2, geometric to 115 at 20, 152/204.67/277.78 at 21–23, ×1.18 per tier after | Proposal. The neutral high-tier curve is open |
| Board | Fresh 01:01, 03:17: current → next level, cash and R$ buttons beside the mat | Live board on every plot: owner's tier, next price, green when affordable, Robux quote. Prompt and cash button buy one step bound to the quoted tier | Observed structure |
| Upgrade rows | A 01:02–01:07: Cash ×1 $1.5K, Health +0% FREE, Carry 5 $5K, Crit 10% $2K, Cooldown −0% $2.5K, Streak 5s $1K | Same rows, caps and first prices. Growth ×1.6, ×1.55, ×4, ×1.55, ×1.55, ×1.5 per rank | Observed (first prices), derived (growth) |
| Upgrade effects | Fresh 30:42–34:26: +0.1×, +10 pp, +1 slot, +0.5 pp, −0.5%, +0.1 s per rank | Same. Crit feeds pet combat, cooldown feeds specials, streak feeds kill streaks, carry feeds cargo capacity | Observed |
| Trails 1–7 | A 04:01, 07:45, Fresh 34:00: +8 free, +15 $3K, +22 $15K, +30 $60K, +40 $240K, +50 $1M, +62 $4M. Speed 30 base, one equipped, bonuses replace | Same numbers. Rows 8–14 continue ×4 per price step with +12–13 speed each | Observed (1–7), proposal (8–14) |
| Auras 1–7 | A 04:09, Fresh 33:55: ×1.5 free, ×2 $9K, ×3 $45K, ×4 $180K, ×5 $820K, ×7 $3.4M, ×10 $17M on Power and HP | Same numbers. Rows 8–14 are ×14 to ×100 at ×5 per price step | Observed (1–7), proposal (8–14) |
| Shop panel | Header with the current effect and source, n/14 owned, horizontal cards: name, rarity, art, stat, buy/equip/unequip, Robux and gift row | Same structure in our chrome. A wallet that can't cover a price shows it muted but still pressable, and the server reports the shortfall. No gift button | Observed structure. Gift is open |
| Opening a shop | W1 stop 2: step onto the counter's bright ring | Entering the ring opens the panel once per visit, and a prompt at the counter reopens it | Inferred |
| Max HP | build/01 neutral table; L19 366 → 403 (+10%) → 604 (×1.5) at Fresh 03:23–03:45 | neutral(level) × health rank × aura, rounded once. A raised maximum adds the difference to current HP | Derived |
| Multipliers | Aura on bench and boss Power (Fresh 15:41 vs 18:58, 33:55–34:06). Rebirth ×1.5 … ×5 on Cash and Power. Index +5% … | Power = aura × rebirth × Index. Cash = cash rank × rebirth × Index, applied to kills and pen income | Observed (aura, rebirth), proposal (stacking order) |
| Rebirth | Fresh 31:19–33:42: levels 10, 20, 30, 40, 50, 75, 100, 150. Resets Power, level and XP. Keeps the wallet, cards, lift and upgrades | Same. +50 levels and +0.5× for each rebirth after the eighth. Refused while carrying unbanked wrappers | Observed (1–8), proposal (later and cargo) |
| Potions | Fresh 17:31–17:45, 24:49–24:56: Luck, Power and Health Potion I, $10K or R$19, three in stock, ×1.5 for 5:00. Bought into Items, then Used. A second dose adds five minutes | Luck, Power and Vital Tonics with the same numbers. Stock refills to three 30 minutes after the first sale of a cycle. Timers are absolute server deadlines shown as HUD chips. Use from the Supply panel or the Pets → Items tab | Observed, proposal (restock cycle) |
| Robux shortcuts | A 01:02 R$9 Cash, R$19 Carry; Fresh 32:24 R$15 Crit and Cooldown, R$9 Streak, R$49 Carry at rank 5; lift R$1 → R$29; trails R$12 → R$69; auras R$19 → R$139; tonics R$19; rebirth skip R$15 → R$59 | 70 developer products, one per item or rank band, each granting exactly what its button quotes. Rows without a recorded price use proposal bands | Observed where filmed, proposal between |
| Gifts | Fresh card rows show a gift button beside each Robux price | Trails, auras and tonics can be bought for another player in the server. A recipient who leaves first receives it on their next join | Observed (button), proposal (delivery rules) |

## Where it lives

| Piece | Files |
| --- | --- |
| Catalog and formulas | `src/shared/Progression.luau` |
| Saved state (schema 6) | `PetRoleProfile.luau`: `stationTier`, `upgrades`, `trails`, `auras`, `rebirths`, `potions` (stock, restock, items, active deadlines), `pendingGifts`. `capacityRanks` stays the carry rank, `paidReceipts` dedupes receipts |
| Cash purchases and rebirth | `PetRoleManager.luau` RoleRequest actions `BuyStation`, `BuyUpgrade`, `Buy/Equip/UnequipTrail`, `Buy/Equip/UnequipAura`, `BuyPotion`, `UsePotion`, `Rebirth`. Each binds to the quoted tier or rank. A success emits an `Upgraded`, `GearChanged` or `Reborn` receipt; a refusal emits a Notice |
| Robux purchases and gifts | `CommerceManager.luau` (`CommerceNet.Request`, `ProcessReceipt`, gift inbox DataStore `SuperheroPetGifts_v1`) and `PetRoleManager.QuoteGrant`, `ApplyPurchase`, `SetGiftIntent`, `CloseGift`. Product IDs: `src/shared/Products.luau`, record in `world/art/cosmetics/products.json` |
| Derived stats | `PetRoleManager.publishEconomy`: avatar MaxHealth and WalkSpeed, player attributes `CritChance`, `BatCooldownMultiplier`, `StreakSeconds`, `TrailEquipped`, `AuraEquipped`, `CashMultiplier`, `PowerMultiplier`, `LuckPotionUntil`, `PowerPotionUntil`, `HealthPotionUntil`, plot attribute `StationTier` |
| Board | `world/PlotFixturePreview.client.luau` (cash and Robux buttons, metal plate bands at 10/20/30) |
| Panels | `src/client/ui/HudDestinations.luau` routes `Upgrades`, `Rebirth`, `Trails`, `Auras`, `Potions` and the gift picker; `PetBinder.luau` Items tab; tonic timer chips in `HudApp.luau` |
| Counters | `src/client/controllers/VendorController.luau` |
| Gear visuals | `src/client/controllers/GearFx.luau` (layer stack below) |
| Cosmetic art | `src/shared/CosmeticArt.luau` (generated). Pipeline below |

## Cosmetic visual stack

The first pass (one 16-frame wisp sprite behind the avatar, four curved beams for the ring, one ribbon) read as flat and thin. The rebuild follows how Roblox VFX artists layer auras and trails. It stacks many small simulated elements around the body, and each layer has one job.

**Research behind it**
- [Feedback on first aura](https://devforum.roblox.com/t/feedback-on-first-aura/2939951): put emitters on every arm, leg and the torso with `LockedToPart` on, so the aura follows the body. Add a separate unlocked emitter so moving leaves a wake. Vary textures and size over life, shift colour over life, and add smoke. A later reply adds that an aura should highlight the character, not bury it.
- [Particle emitters](https://create.roblox.com/docs/effects/particle-emitters) and the [ParticleEmitter reference](https://create.roblox.com/docs/reference/engine/classes/ParticleEmitter.md):
  - **Flipbooks:** Grid8x8 at 1024² gives 64 frames. OneShot spreads the frames over each particle's `Lifetime`. `FlipbookBlendFrames` crossfades between frames, and the docs advise transparent spacing between frames.
  - **Draw order and blending:** `ZOffset` moves particles toward or away from the camera without changing their size. `LightEmission` 1 is additive.
  - **Shapes:** Sphere and Cylinder shapes misrender on Attachments.
  - **Limits:** at most 400 particles/s on desktop and 100/s on mobile, and large overlapping particles cost the most.
- [Trail reference](https://create.roblox.com/docs/reference/engine/classes/Trail.md): `MaxLength` caps the trail in studs, `FaceCamera` keeps it visible from every angle, and `WidthScale` cannot exceed 1. This means each layer's width comes from its attachment spacing.
- [Orbiting trail technique](https://devforum.roblox.com/t/physics-based-vfx-creation-overview-part-2/3617845): a small orbiting part carrying a Trail draws the ring.
- [Niagara Flipbook Baker guide](https://dev.epicgames.com/documentation/en-us/unreal-engine/niagara-flipbook-baker-quick-start-guide-in-unreal-engine): 8×8 at 1024² with 128 px tiles, 30 fps default, and premultiplied output that must be divided by alpha. The capture does that division.

**Aura layers** (`src/client/controllers/GearFx.luau`)

| Layer | Texture | Emitter | Job |
| --- | --- | --- | --- |
| Ring | `ring_<id>` (top view, 1.6 s) | Flat under the feet (`VelocityPerpendicular`), two overlapping, random rotation | Ground print: orbiting motes, comet streaks, pulse ring, sigil ring, motif accent |
| Under | `fx_smoke` tinted dark | Torso volume, normal blend, ZOffset −1.6 | Holds additive layers on grass, sand and snow (game-vfx skill: dark under-layer) |
| Glow | `fx_glow` | Behind the body, additive | Coloured bloom |
| Flames | `body_<id>` (side view, 1.0 s) | Torso volume, locked, ZOffset −0.9, ~16/s at size 5, LightEmission 0.35 | The motif lick behind the body |
| Limbs | `body_<id>` | Every arm and leg volume, locked | Follows run and attack animations |
| Front | `body_<id>` | Upper torso, 35% transparent, ZOffset +0.6 | Depth without hiding the avatar |
| Wisps | `fx_wisp` | Unlocked, `FacingCameraWorldUp` | A wake while moving |
| Accent | Motif element (`fx_sparkle`, `fx_shard`, `fx_bolt`, `fx_bubble`, `fx_smoke`, `fx_wisp`) | Torso volume | Identity: glitter, frost, lightning, bubbles, void smoke |
| Comets | `strip_comet` + `fx_sparkle` | 1–3 tilted orbiting attachment pairs with Trails (count by rarity) | Orbit ring in 3D, smears into a comet wake when running |
| Light | PointLight | Root | Tints the avatar and the floor |

Motifs: Spark and Gilt are glitter fountains. Gust, Tidal and Genesis are spiral strands; Tidal adds bubbles and Genesis is two-tone with stars. Rime and Prism are frost shards; Prism shards get a per-particle rainbow hue. Jade, Cinder, Solar and Eclipse are flames; Eclipse puts a dark smoke corona under gold tongues. Volt is branching bolts that change shape 14 times a second. Void and Nebula are void smoke pulled inward with spiral wisps and motes.

**Trail layers**: the item's braided ribbon strip on a 2.8-stud band (mostly normal blend so its colour holds on bright ground), a 4-stud glow band tinted to the item's deep colour (`strip_glow`) and a 0.64-stud hot core (`strip_core`), each capped by `MaxLength` (16, 11 and 8 studs). An accent element sheds while running. Legendary and higher trails add rising wisps from the feet.

**Scaling.**
- Rarity scales density (×0.82 Common to ×1.3 Cosmic) and the comet count.
- Effects quality and Reduced Effects cut particle rates to 60% or 40%, never layers.
- Other players' gear follows "Others' Trails & Auras" and switches off beyond 140 studs from the camera.

## Cosmetic art pipeline (Niagara)

Every trail, aura and shared element is a multi-emitter Niagara particle simulation authored in Unreal Engine 5.8 in a dedicated project, `D:\Roblox\SuperheroPets\vfx\unreal\Cosmetics`. [`tools/niagara/cosmetic_niagara.py`](../../../tools/niagara/cosmetic_niagara.py) builds them through the Niagara toolset.

**Systems.**
- Each system holds 3–6 Fountain-derived sprite emitters under `/Game/CosmeticVFX/<Aura|Trail|Shared>/NS_<name>`.
- Each emitter has a spawn window, bursts, and a per-particle random start position and velocity (from `Particles.MaterialRandom`).
- Forces available per emitter: gravity, drag, curl noise, vortex and point attraction.
- Colour and size over life come from HLSL expressions in SetParameters modules.
- Shape materials (`M_Cos_soft`, `star`, `shard`, `prism`, `streak`, `smoke`, `ring`, `bubble`, `glow`) read particle colour and random.

CPU VM gotchas: there is no `smoothstep`, so the builder writes it out, and `frac` keeps the sign of a negative input, so every per-particle random wraps `sin` in `abs` (before that fix, half the speeds fell below their minimum and trail lanes drifted off the strip). An unattended editor will not replace an existing package, so clear `Content/CosmeticVFX/<Aura|Trail|Shared>` on disk before each bake; `build_system` fails loudly if creation is refused. Tonic bottles stay one-particle sprites from `cosmetic_shaders.py`.

1. **Bake.**
   - Run `UnrealEditor.exe Cosmetics.uproject -ExecutePythonScript=tools/niagara/bake_cosmetics.py` with `COSMETIC_TAKE` set to a fresh D-drive folder.
   - Optional: `COSMETIC_ONLY=body:A07,ring:A07,...` re-bakes a subset; `COSMETIC_QUIT=1` closes the editor afterwards.
   - What it captures:
     - Each OneShot element: 64 frames over its life, side view for licks and shared elements, top view for rings.
     - Each strip: one steady-state frame, 1024×256 or 1024×128.
     - Each trail card: one S-curve capture.
   - A system that fails to compile, or a frame that shows nothing or the default material, fails the take.
2. **Review.** `uv run --with pillow python tools/niagara/cosmetic_contact.py <take> <out.jpg> [body/A07 ...]` shows eight frames of each element over grass, sand and a dark background.
3. **Pack.** `uv run --with pillow python tools/niagara/pack_cosmetics.py <take> <packed>` produces the following, each cell with a 2 px transparent border:
   - the 8×8 sheets
   - the strips, with the tail faded
   - aura cards composited from each aura's own elements around our figure
   - trail cards from the S-curve capture behind the running figure
   - the developer product icons
4. **Upload.** `node tools/upload_cosmetics.js <packed>` uploads changed images for the game's group and regenerates `CosmeticArt.luau` (`Card`, `Trail`, `AuraBody`, `AuraRing`, `Fx`, `Strip`). Receipts are kept in `world/art/cosmetics/cloud-ids.json`.

## Play check (2026-11-28, cloud place 80629123213061)

Run through the real `RoleRequest` and `CommerceNet` paths from a seeded profile:

| Check | Expected | Seen |
| --- | --- | --- |
| New profile | $100, 0 Power, L1, 100 HP, speed 30, lift tier 1 | Same |
| L19 neutral HP → free health rank → Spark Orbit | 366 → 403 → 604 | 366 → 403 → 604 |
| Chalk then Fern Ribbon | speed 38, then 45 for $3K | 38, 45, wallet −$3,000 |
| Rime Orbit ×3 at L19 with one health rank | 1,208 HP for $45K | 1,208 |
| Second request on a spent rank | refused | "Upgrades changed. Check the new price." |
| Lift tiers 1→2→3→4 from $1,070 | $250, $315, $397 | $820, $505, $108 left; board "Level 4 → 5 · $500 · R$ 1" |
| Training at tier 4 with ×1.5 | ~11 Power per rep | 15 reps in 4 s, 165 Power |
| Power Tonic ×2, then a fourth purchase | ~10:00 running, ×2.25 Power, sold out with a 30-minute restock | 9:58, ×2.25, "sold out · restocks in 29:57" |
| Vital Tonic, then its expiry | 604 → 906, back at expiry | 906, max HP dropped back when it expired |
| Rebirth at L9, then at L12 | refused; then L1 / 0 Power, ×1.5, lift and wallet kept | Same |
| Robux trail request | product prompt for that item | "Buy item · Tide Ribbon Trail" (test purchase), completion waits on the owner's click |
| Shops on the counter rings | Trails, Auras, Potions panels with live states and rendered art | All three, plus Upgrades from the HUD |

The first visuals (one wisp sprite, a beam dial and a single ribbon) were replaced by the layered stack above.

### Layered gear check

The layered gear was checked in the same place on the lime hub grass. Each item was seeded through `EchowingStudioBridge` `seed` and captured at 6.5 studs and at gameplay distance. The sheet is [cosmetic-gear-play-check.jpg](../../evidence/cosmetic-gear-play-check.jpg).

| Check | Seen |
| --- | --- |
| Layers built for Cinder Orbit + Cinder Ribbon | Built: ring, under, glow, flames, 8 limbs, front, wisps, accent, 2 comets with dust, light. Trail: ribbon, glow, core, accent, wisps. No blank textures |
| Motifs at the same angle | Cinder: fire engulfing the body. Prism: rainbow shards with comet arcs. Volt: yellow lightning. Spark (Common): light gold glitter. Genesis (Cosmic): teal spiral lattice with 3 comets |
| Running laps at 40 studs/s | Wide gold braided ribbon behind the hips; comet orbits smear into arcs |
| Reduced Effects | Same 11 layers; particle rate 101/s → 42/s; flames still read |
| Fresh uploads | Blank for a few minutes while Roblox generates the asset ("content representation is being generated"), then all 52 runtime textures preload |

**Fixes made during the check:**
- **Licks:** bigger and denser, at lower LightEmission so their colour holds on bright grass.
- **Dark underlayer:** thicker.
- **Volt:** bolts at half rate, tinted yellow.
- **Trail bands:** wider, mostly normal blend.
- **Strip alpha:** lifted by `alpha ** 0.72` in the packer.
- **Aura light:** softer at high tiers, because Cosmic tinted the avatar pink. This one has not been re-checked in Play.

**Product icons:** the 26 trail and aura developer product icons now use the new card art (PATCH `imageFile`, 204).

## Open

- **Neutral lift curve above tier 1 and stacking order.** Settling these needs a recording: hold one lift tier, kit and Index state, read 20 consecutive gains, swap only the aura, read 20 more, then repeat with one Power potion.
- **Rebirth with cargo.** Record a rebirth while carrying a wrapper and bank afterwards.
- **Trail and aura rows 8–14, tonic restock cycle and later Robux bands** are proposals until a recording shows them.
- **Gear on other players.** Hiding other players' gear beyond 140 studs and the "Others' Trails & Auras" toggle are code paths only. Check them in a two-player test.
- **Gear on low-end mobile.** Measure the frame rate with several auras on screen.
