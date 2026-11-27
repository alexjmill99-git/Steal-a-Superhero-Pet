# Exit screen and offline card income

When the player clicks Exit, the user reports seeing **Before you go!** The supplied screenshot makes an explicit economic promise: cards keep earning while the player is away. It gives that player an hourly rate and a next-day projection. The two recordings establish live training and base income. Neither shows this quoted player returning and receiving the projected amount. [Original exit screenshot](evidence/exit-offline.png)

## What the player sees

| Reading order | Visible text or element | Design function |
| --- | --- | --- |
| 1 | “YOU EARN CASH OFFLINE” above and below the panel in large rainbow text with a heavy dark outline | The headline can be read even if the player looks past the modal. |
| 2 | Cash icon, “Before you go!” and a large red X in the upper-right of the header | Identifies an interruption associated with departure and gives it a visible close affordance. |
| 3 | “Your cards keep earning while you're away!” with a blue sleep symbol | Names the inventory that creates the benefit. |
| 4 | “Come back tomorrow for $644K!” with a wrapped gift | Converts an hourly system into a concrete reason to return. The daily calendar is a different source of rewards. |
| 5 | Oversized cash bundle beside the green “+$26.8K / hour” strip, with a radial burst behind it | Supplies a rate against which the next-day figure can be judged. |
| 6 | Large green “OKAY!” button centered at the foot | Acknowledges the message. The image does not establish what either button did next. |

The image is 1331 × 1436. The rainbow-edged panel spans approximately x 8–94% and y 18–82% **of the supplied image**. Pale sky, studded walls and the grassy home area remain visible behind it. The central dark translucent body makes the white text readable. Two purple message rows sit above the larger green figure. The screenshot does not establish the original device, viewport crop, animation or z-order relative to Roblox’s native menu.

## What the two numbers tell us

At face value, $26,800 × 24 = $643,200. Both screenshot values have been shortened independently. For example, a raw rate of $26,830.80/hour produces $643,939.20 in 24 hours. Rounded like the screenshot those read **$26.8K/hour** and **$644K**. Generate both strings from the precise rate. Multiplying the abbreviated hourly text will introduce a visible discrepancy.

The screenshot supports a roughly one-day projection. It provides no exact absence duration, cap, offline percentage, comparison with this player’s online rate, eligibility of boosts, or evidence that the rate came from the $71/s or $109/s seen in the first video. Those are separate observations. There is also no evidence that the native leave button performed the grant or that dismissing the panel claimed anything.

## Build rule for the new game

**Proposed starting configuration.** Offline production uses 10% of the eligible income from the player's assigned pen pets, up to 24 hours per absence. Calculate the rate after pet evolution ranks, earned collection bonuses, permanent cash upgrades and rebirth modifiers. Exclude the primary and temporary boosts. Both numbers are prototype assumptions. Before finalizing reference parity, ask the owner for a timed absence showing the prior base rate and wallet, the exit forecast and the actual return credit.

| Quantity | Proposed calculation |
| --- | --- |
| Hourly projection | `penCashPerSecond × 0.10 × 3600` |
| Next-day projection | `penCashPerSecond × 0.10 × min(86400, capSeconds)` |
| Elapsed absence | `clamp(serverJoinUTC − lastSettledOrCheckpointUTC, 0, capSeconds)` |
| Award on return | `floor((savedOfflineCentsPerSecond × elapsedSeconds + savedRemainderCents) / 100)` cash units; retain the leftover cents, using fixed precision sufficient to represent the saved rate. |
| Example profile | At $74.53/s eligible online income, the offline rate is $7.453/s. One hour credits $26,830 and retains $0.80. A continuous 24-hour absence credits $643,939 and retains $0.20 from a zero remainder. |

**Departure.** A player can open an in-experience departure summary and dismiss it with X or Okay. Dismissal resumes the previous game state and does not move currency. If the team also displays the forecast around the Roblox menu, treat `GuiService.MenuOpened` as an escape-menu signal. It applies to settings and resume as well as departing. Respect native focus, the native Leave flow, and any immediate disconnect; delivery of the message is never a prerequisite for saving. Test the actual client/menu layering before relying on it for visibility. The screenshot does not identify the reference game’s hook. [GuiService menu events](https://create.roblox.com/docs/reference/engine/classes/GuiService)

**Server checkpoint.** Settle live income to the checkpoint time before changing a pen assignment, equipping an earner or changing any permanent multiplier. Save wallet, fine-grained remainder, assignments, eligible rate, authoritative timestamp and profile version together. At a clean departure, settle through the departure time, close the online interval and persist its ending rate. Keep regular checkpoints for a crash. After a server crash, use the last *durably settled* checkpoint as the restart boundary. Uncommitted live play between a crash and that checkpoint can only be compensated at the saved offline rate under this fallback. [Player data and purchasing](https://create.roblox.com/docs/cloud-services/data-stores/player-data-purchasing) · [PlayerRemoving](https://create.roblox.com/docs/reference/engine/classes/Players#PlayerRemoving)

**Return.** Acquire the profile session, settle the previous interval once, update wallet and remainder, write the new session/checkpoint and a settlement ID in one durable transition. Only then show “While you were away” with elapsed time, credited cash and new balance. The arrival receipt is a proposed addition for the new game. A repeated load, client reconnect or double tap must be able to redisplay the receipt without creating another credit. Opening a menu, character respawn and ordinary server-side state refresh never start a second offline interval. If the profile cannot load, show a retry state and keep the persisted balance intact. [Roblox data stores](https://create.roblox.com/docs/cloud-services/data-stores)

## Acceptance cases

| Starting condition | Required result under the proposed rule |
| --- | --- |
| Empty pen after a five-hour absence | Zero cash from cards. Show how assigning a pet starts earning in the pen. Suppress a misleading cash gift forecast. |
| $74.53/s assigned; open and close the exit summary 3 times | Stable projection of $26.8K/hour and $644K tomorrow, with zero grants from viewing. Online time continues to settle normally. |
| $74.53/s assigned; leave for 30 minutes | Credit $13,415 once and retain $0.40 from a zero remainder. A second server retry gets the same receipt. |
| Same profile away for 48 hours | Cap eligible time at 24 hours, credit $643,939 from a zero remainder, show that the cap was reached. |
| Equip Frostveil Fox (reference Frostbite) before leaving an otherwise $109/s profile | Last durable eligible rate falls to $71/s for this fixture. At 10% the new offline forecast is $25,560/hour, with no $38/s double count. This is a separate test profile from the screenshot. |
| Rejoin quickly, buy an upgrade, then leave again | Settle the old interval at its saved rate, apply the purchase, and start the next interval at the new rate. A later balance change must not reprice an already completed absence. |
| Clock skew, failed save or duplicate server join | Clamp negative elapsed time to zero. Two sessions cannot own and settle the same interval. The next successful load uses the last committed checkpoint. |
| Native quit, abrupt device close and ordinary respawn | Both departures lead to one eligible calculation on next join. Respawn is part of the current session. A missing departure popup cannot swallow earned offline cash. |
