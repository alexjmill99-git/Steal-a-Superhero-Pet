return {
	kind = "quadruped_jointed",
	note = "Batch b05. Minimal distinct cast entries only (abilities belong to the ability overhaul). The two straight horns ride the head; the head leads every cast.",
	lead_joint = "Head",
	cycle = {
		idle_s = 0.85,
		travel_s = 0.52,
	},
	breath = {
		amp = 0.022,
		period_s = 2.6,
	},
	bob = {
		travel = 0.06,
	},
	gait = {
		front_swing_deg = 14.0,
		hind_swing_deg = 12.0,
		front_lower_flex_deg = 28,
		front_paw_flex_deg = -4.0,
		front_toe_off_deg = -0.5,
		hind_lower_flex_deg = -25.0,
		hind_paw_flex_deg = 0.0,
		hind_toe_off_deg = 0.0,
		front_stance_comp = 0.7,
		hind_stance_comp = 0.9,
		paw_flat = 1.0,
	},
	gait_note = "S34 paw-height sweep (D:/Roblox/SuperheroPets/pet-forge/S34/gait-search-14-12.json, bob 0.06): the template defaults already kept swinging hooves +0.05..+0.29 and planted hooves 0.00..+0.11; the tuned keys keep swinging +0.038..+0.18 and planted -0.000..+0.09 studs.",
	secondary = { {
			bone = "Body",
			angles = { 0, 0, 2.0 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Head",
			angles = { 4, 0, 0 },
			source = "listen",
		}, {
			bone = "Head",
			angles = { 0, -4, -3 },
			source = "step",
			mirror = false,
		}, {
			bone = "Head",
			angles = { -3, 0, 0 },
			source = "travel",
		}, {
			bone = "TailBase",
			angles = { 0, 18, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailBase",
			angles = { 12, 0, 0 },
			source = "listen",
		}, {
			bone = "TailArc",
			angles = { 0, 14, 0 },
			source = "listen",
		}, {
			bone = "TailArc",
			angles = { 0, 12, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailArc",
			angles = { 6, 0, 0 },
			source = "travel",
		}, {
			bone = "TailBase",
			angles = { 8, 0, 0 },
			source = "travel",
		} },
	secondary_note = "A light, upright trot: the long legs flick, the banded horns hold steady against the stride and sway slightly, and the tufted tail flicks.",
	turn = {
		style = "head_first",
		full_rate = 3.0,
		lean_deg = 5,
		head_lead_deg = 18,
		tail_counter_deg = 18,
	},
	idle_accent = {
		name = "horn dip and hoof scrape",
		period_s = 6.0,
		delay_s = 2.4,
		duration_s = 1.4,
		pose = {
			Head = { 10, 18, 8 },
			FrontL = { 10, 0, 0 },
			FrontPawL = { -22, 0, 0 },
			TailBase = { 0, 20, 0 },
		},
	},
	recovery = {
		body_drop = 0.8,
		breath_amp = 0.03,
		breath_period_s = 3.2,
		pose = {
			Head = { -6, 12, 0 },
			TailBase = { 8, 12, 0 },
			["Front{S}"] = { 50, 0, 0 },
			["FrontLower{S}"] = { 5, 0, 0 },
			["FrontPaw{S}"] = { -40, 0, 0 },
			["Hind{S}"] = { -45, 0, 0 },
			["HindLower{S}"] = { -20, 0, 0 },
			["HindPaw{S}"] = { 35, 0, 0 },
		},
	},
	casts = {
		S34BeaconTap = {
			slot = 1,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "dips both horn tips forward in a short quick-draw tap",
			},
			windup = {
				Head = { -12, 0, 0 },
				Body = { -2, 0, 0 },
				FrontL = { 8, 0, 0 },
			},
			follow = {
				Head = { 16, 0, 0 },
				Body = { 3, 0, 0 },
				FrontR = { 12, 0, 0 },
			},
			body = {
				windup = { 0, -0.04, 0.14 },
				follow = { 0, 0.03, -0.32 },
			},
		},
		S34TwinMastArc = {
			slot = 2,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "swivels the head to one side, then sweeps the horns across to aim the twin tips apart",
			},
			windup = {
				Head = { 0, 22, 4 },
				Body = { 0, 8, 0 },
				TailBase = { 0, -10, 0 },
			},
			follow = {
				Head = { 0, -22, -4 },
				Body = { 0, -8, 0 },
				TailBase = { 0, 10, 0 },
			},
			body = {
				windup = { 0.1, -0.03, 0.08 },
				follow = { -0.12, 0.02, -0.14 },
			},
		},
		S34SignalLoss = {
			slot = 3,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "drops the head low between the forelegs as the signal collapses inward, then lifts",
			},
			windup = {
				Head = { -18, 0, 0 },
				["Front{S}"] = { -8, 0, -6 },
				["Hind{S}"] = { 6, 0, -4 },
			},
			follow = {
				Head = { 8, 0, 0 },
				["Front{S}"] = { 8, 0, 6 },
				["Hind{S}"] = { -6, 0, 4 },
				TailBase = { -8, 0, 0 },
			},
			body = {
				windup = { 0, -0.2, 0.0 },
				follow = { 0, 0.1, -0.1 },
			},
		},
		S34BearingSweep = {
			slot = 4,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "winds the head around its neck and sweeps the horn pair in a wide circle",
			},
			windup = {
				Head = { 0, -28, 10 },
				Body = { 0, -6, 4 },
			},
			follow = {
				Head = { 0, 28, -10 },
				Body = { 0, 6, -4 },
				HindR = { 10, 0, 0 },
			},
			body = {
				windup = { -0.1, 0, 0.06 },
				follow = { 0.12, 0, -0.1 },
			},
		},
		S34BeaconArray = {
			slot = 5,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rears the forebody, then drives the head down and forward as the array fires",
			},
			windup = {
				Head = { -20, 0, 0 },
				Body = { 7, 0, 0 },
				["Hind{S}"] = { -8, 0, 0 },
				TailBase = { 10, 0, 0 },
			},
			follow = {
				Head = { 22, 0, 0 },
				Body = { -5, 0, 0 },
				["Front{S}"] = { 12, 0, 0 },
				TailBase = { -12, 0, 0 },
			},
			body = {
				windup = { 0, 0.16, 0.12 },
				follow = { 0, -0.1, -0.4 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "BowhornRig",
}
