# Echowing sonar and impact

## What the recordings show

| Source | Visible change | Implication for Echowing |
| --- | --- | --- |
| C 02:31.40–02:32.50, Slugger E | Fine loops wind around the bright avatar. A much broader white front appears at about 02:32.13. Separated hoops and sparks remain after the core recedes. | Put the intake at the emitter, give the moving body an open middle and concentrate the brightest edge at release and contact. |
| C 02:35.85–02:36.57, Slugger R | A band sweeps across the grass. Bright trajectories climb above it while the HUD stays readable. The camera reframes late in the sequence. | Give the fan a low sweep and a lofted flight with visibly different timing. Keep a stable chase view for the returning echoes. |
| A 05:42.00–05:42.80, occupied boss fight | A concentrated flare crosses the boss and separates from the outgoing white stroke. The red warning and checkerboard ground remain visible. The view moves during combat. | Use a short light at the contact point, a target reaction and a longer, open visual tail. |
| Pet 2 01:15.5–01:20.5 and 02:21–02:27 | A red edge vignette pulses across the Canyon exchange. In the Meadow a yellow pool grows around the avatar, flares near 02:24.6 and leads into a collection reveal. | Preserve red edge feedback for incoming damage and the long gold glow for rewards. Echo attacks use a cyan pulse localized to the caster or contact. |

**Measurement.** We sampled at 30 frames per second, resized to 640 × 360. In the same 340 × 212 central crop, pixels above luminance 242/255 occupied 1.75–18.96% during C's E excerpt and 0.64–11.30% during R. These are image readings influenced by the avatar's persistent glow. They do not isolate a light source or specify engine brightness.

For camera movement we matched 11 × 11 textured background patches across consecutive frames within a six-pixel search radius. We kept pairs with at least five accepted matches. All 14 accepted R pairs and 17 accepted E pairs had median displacement of zero pixels. In the boss clip, accepted pair medians went as far as five pixels horizontally. Input, tracking and camera shake cannot be distinguished in that fight. The original shake amplitude, field-of-view settings and light object types remain open.

## Research applied to this build

Roblox distinguishes local illumination from bloom. A PointLight's range controls the surface area it reaches, while brightness peaks at the source. Bloom spreads high pixel values across the image. Echowing uses one pooled cyan light shared across visible casts so the caster, ground or nearby target catches a short pulse. The sheets supply their own soft glow at reduced quality. [Roblox light sources](https://create.roblox.com/docs/effects/light-sources) · [Roblox post-processing](https://create.roblox.com/docs/environment/post-processing-effects)

Sugiyama and Inoue compared shake, hit-stop, slow motion and combinations in a controlled 3D kicking game. At 0.1–0.2 seconds their participants rated the combined conditions above the individual effects. The advantage was absent at 0.4 seconds. For this game that supports trying a short contact cue and reserving the long tail for the ability artwork. The following values are authored tuning for Echowing. [Original study, abstract and experimental setup](https://www.jstage.jst.go.jp/article/digrajprocsummer/2026/0/2026_11/_pdf/-char/en)

Player-cast E and Q kick the local camera away from a confirmed impact and settle it back over 120 and 170 ms respectively. Distance attenuates the impulse. Reduced Effects, Roblox reduced motion and VR suppress the kick. Autonomous casts and observers see the world-space cue. Hit-stop briefly slows the owner's presentation clock on a landed manual attack. Movement, damage and cooldowns keep server time. The E/Q light gathers at the hand or bat socket and peaks at contact, with an 11- or 17-stud range respectively. [Roblox camera behavior](https://create.roblox.com/docs/workspace/camera)

## The five moves

| Input | Temporary 3D form | Niagara artwork and motion |
| --- | --- | --- |
| M1 · Echo Sweep | A scalloped wing membrane unfurls across the existing 120° fan. Dark webbing lies between raised cyan finger bones. | Separated wing-edge echoes mark positions along the sweep and fade before the following swing. |
| E · Resonant Burst | The arm throws one folded cyan crest. Two fine rings separate from its leading edge 93 and 163 ms after release. | The source sheet follows the posed hand or bat socket. The baked fold rides the moving lip and thins into the wake. The confirmed hit plants the flash and floor print. |
| F · Needle Note | Twin vibrating tines frame the center of the moving 16-stud front. | A pulsing waveform runs down the corridor, with a short terminal accent. |
| R · Echo Fan | Spectral bats flap out on diverging bearings, rise across the semicircle and turn home. | Three answering calls appear at a time in each return accent. The returning flock is visual. |
| Q · Overdrive Chorus | Three tilted standing waves travel compressed and open into a large, hollow resonator at the endpoint. | Three interference patterns rotate through one another and leave a fading overtone at the center. |

The systems and materials are stored in `tools/niagara/Content/PetVFX/Echowing`. Each has a 1024 × 1024 RGBA sheet with sixteen 256-pixel cells captured in Unreal Engine 5.8. The server continues to own every hit and its original footprint. The renderer uses the existing cast clock, pooled geometry and quality tiers.

## Studio verification

In the isolated E take, the stationary avatar's hand traveled 1.7 studs through wind-up. A separate Yard cast hit three enemies. The moving manual cast kept its crest at reduced effects, and an autonomous bat cast hit the guardian. The open-field comparison aligns the first visible crest in Slugger C at 02:32.07 with the native release at about 00:01.20. [Play at full and one-third speed](../../evidence/echowing-e-crest-comparison.mp4)

All five manual casts hit two or three Yard enemies in a fixed-camera run. All five restricted image textures loaded successfully and their mounted emitters fired. The full-effects run peaked at 154 visible membrane and spar parts, returned to zero after the tail, reached light brightness 2.8, and displaced the camera by at most 0.128 studs in this shot. With Reduced Effects enabled, solid shapes remained visible and the measured camera displacement and light brightness were both zero. The fixed-camera capture isolates the authored impulse from ordinary tracking. [Five casts in Play](../../evidence/echowing-sonar-casts.mp4) · [Timestamped reference comparison](../../evidence/echowing-sonar-comparison.jpg)
