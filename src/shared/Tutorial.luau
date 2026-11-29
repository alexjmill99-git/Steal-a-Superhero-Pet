--!strict
-- First-session tutorial steps (reference-analysis/build/production/tutorial-build-plan.md §4).
-- Order and pointer kinds follow Fresh 00:49–03:45; every string is our own wording.
-- state.tutorial: 0 = no starter yet, 1..#Steps = current step, #Steps + 1 = complete.
--
-- pointer.kind:
--   "world"   route + outline + arrow to a world path (resolved by the client Waypoint)
--   "enemy"   nearest living enemy of `zone` (field target, re-picked as enemies fall);
--             `fallback` is pointed at until one is in range
--   "guardian" the live guardian of `zone`
--   "hud"     dim + arrow chain over HUD controls (`chain`: control names, see client Spotlight)
-- bar: "xp" | "level10" | "guardian" | "station" | nil
-- hidden: no objective text (the reference shows none while the panel is open)

export type Pointer = {
	kind: string,
	path: string?,
	zone: string?,
	fallback: string?,
	chain: { { control: string, side: string } }?,
}
export type Step = {
	id: string,
	text: string,
	sub: string?,
	bar: string?,
	hidden: boolean?,
	pointer: Pointer?,
}

local YARD = "CalibrationYard"

local Steps: { Step } = {
	{ -- Fresh 00:49 "Lift weights on your bench"
		id = "Train",
		text = "Train at your lifting deck",
		bar = "xp",
		pointer = { kind = "world", path = "Plot.TrainingPoint.TrainingDeckHull" },
	},
	{ -- Fresh 01:01.2 "Defeat Noobs to reach Level 10" + sub-line
		id = "Level10",
		text = "Defeat enemies to reach Level 10",
		sub = "Click to attack • Press E, F for pet powers!",
		bar = "level10",
		pointer = { kind = "enemy", zone = YARD, fallback = "Hub.FieldEntrance" },
	},
	{ -- Fresh 01:16.8 "Defeat the Noob King"
		id = "Guardian",
		text = "Defeat the Yard Custodian",
		sub = "Click to attack • Press E, F for pet powers!",
		bar = "guardian",
		pointer = { kind = "guardian", zone = YARD, fallback = "Regions.CalibrationYard.Court.GuardianMark" },
	},
	{ -- Fresh 01:30 "Grab his loot!"
		id = "Loot",
		text = "Grab its loot!",
		pointer = { kind = "world", path = "Regions.CalibrationYard.Court.PostKOChestPreview" },
	},
	{ -- Fresh 01:32 "Take the portal home"
		id = "Bank",
		text = "Take the portal home",
		pointer = { kind = "world", path = "Regions.CalibrationYard.Court.ReturnBeacon" },
	},
	{ -- Fresh 02:00.8 "Open your pack": Abilities (left arrow) → pack tile (left) → Open 1 (down)
		id = "Open",
		text = "Open your pack",
		pointer = {
			kind = "hud",
			chain = {
				{ control = "Pets", side = "right" },
				{ control = "PackTile", side = "right" },
				{ control = "OpenOne", side = "top" },
			},
		},
	},
	{ -- Fresh 02:38–02:40 Cards tab (up arrow) → Equip Best (down arrow); no visible objective
		id = "EquipBest",
		text = "Equip your best pet",
		hidden = true,
		pointer = {
			kind = "hud",
			chain = {
				{ control = "Pets", side = "right" },
				{ control = "PetsTab", side = "bottom" },
				{ control = "EquipBest", side = "top" },
			},
		},
	},
	{ -- Fresh 03:01.8 "Put a card on a holder"
		id = "Pen",
		text = "Put a pet in your pen",
		pointer = { kind = "world", path = "Plot.PenDispatch.Case" },
	},
	{ -- Fresh 03:14 "Upgrade your bench"
		id = "Station",
		text = "Upgrade your lifting deck",
		bar = "station",
		pointer = { kind = "world", path = "Plot.TrainingPoint.UpgradeStand.Case" },
	},
	{ -- Fresh 03:19 "Claim your free upgrade": Upgrades button (up arrow below) → FREE (down)
		id = "Health",
		text = "Claim your free upgrade",
		pointer = {
			kind = "hud",
			chain = {
				{ control = "Upgrades", side = "bottom" },
				{ control = "FreeUpgrade", side = "top" },
			},
		},
	},
	{ -- Fresh 03:24 "Claim your free trail"
		id = "Trail",
		text = "Claim your free trail",
		pointer = { kind = "world", path = "Hub.VendorCourt.TrailCounter" },
	},
	{ -- Fresh 03:32 "Claim your free aura"
		id = "Aura",
		text = "Claim your free aura",
		pointer = { kind = "world", path = "Hub.VendorCourt.AuraCounter" },
	},
	{ -- Fresh 03:37.6 objective leaves; Daily Rewards opens itself; Day 1 claim
		id = "Daily",
		text = "Claim your daily reward",
		hidden = true,
		pointer = { kind = "hud", chain = { { control = "ClaimDaily", side = "top" } } },
	},
}

local index: { [string]: number } = {}
for i, step in Steps do
	index[step.id] = i
end

local Tutorial = {
	Steps = Steps,
	Index = index,
	Complete = #Steps + 1,
	StarterSpecies = "S02", -- owner 2026-11-28: the first pack always holds Echowing
	DailyPack = "Relay", -- Day 1 reward tier (HudDestinations rewards[1] "Relay Hero Pack")
	YardZone = YARD,
}

function Tutorial.Get(step: number): Step?
	return Steps[step]
end

function Tutorial.Done(step: number): boolean
	return step >= #Steps + 1
end

return table.freeze(Tutorial)
