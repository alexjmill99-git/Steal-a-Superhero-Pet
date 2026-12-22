return {
	kind = "quadruped_jointed",
	note = "Batch b03. Minimal distinct cast entries only (abilities belong to the ability overhaul).",
	lead_joint = "TailBase",
	cycle = {
		idle_s = 0.82,
		travel_s = 0.54,
	},
	breath = {
		amp = 0.024,
		period_s = 2.6,
	},
	bob = {
		travel = 0.08,
	},
	springs = {
		TailBase = 11,
		TailArc = 9,
		["TailFan{S}"] = 8,
	},
	gait = {
		front_swing_deg = 24,
		hind_swing_deg = 22,
		front_lower_flex_deg = 25,
		front_paw_flex_deg = 0,
		front_toe_off_deg = -20,
		hind_lower_flex_deg = -27,
		hind_paw_flex_deg = 18.5,
		hind_toe_off_deg = -20,
		front_stance_comp = 0.5,
		hind_stance_comp = 1.6,
		paw_flat = 1.0,
	},
	secondary = { {
			bone = "Head",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "Head",
			angles = { -4, 0, 0 },
			source = "travel",
		}, {
			bone = "TailBase",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 0, 6, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailBase",
			angles = { 8, 0, 0 },
			source = "travel",
		}, {
			bone = "TailArc",
			angles = { -3, 0, 0 },
			source = "listen",
		}, {
			bone = "TailArc",
			angles = { 0, 0, 5 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailArc",
			angles = { 6, 0, 0 },
			source = "travel",
		}, {
			bone = "TailFan{S}",
			angles = { 0, 0, 5 },
			source = "listen",
		}, {
			bone = "TailFan{S}",
			angles = { 4, 0, 0 },
			source = "travel",
		} },
	secondary_note = "The skunk waddles shoulder to shoulder with the head counter-rolling; the tall fan sways with the step, trails back at speed, and its two lobes breathe apart at rest.",
	turn = {
		style = "head_first",
		full_rate = 3,
		lean_deg = 7,
		head_lead_deg = 13,
		tail_counter_deg = 12,
	},
	idle_accent = {
		name = "fan shake",
		period_s = 6.4,
		delay_s = 2.8,
		duration_s = 1.0,
		pose = {
			Head = { -8, 16, 0 },
			TailBase = { -6, 0, 0 },
			TailArc = { -8, 8, 0 },
			TailFanL = { 0, 0, 14 },
			TailFanR = { -8, 0, 4 },
		},
	},
	recovery = {
		body_drop = 0.3,
		breath_amp = 0.028,
		breath_period_s = 3.0,
		pose = {
			Head = { -14, 0, 0 },
			TailBase = { 20, 0, 0 },
			TailArc = { 16, 10, 0 },
			["TailFan{S}"] = { 8, 0, -4 },
			["Front{S}"] = { 26, 0, 0 },
			["FrontLower{S}"] = { -30, 0, 0 },
			["Hind{S}"] = { 18, 0, 0 },
			["HindLower{S}"] = { -28, 0, 0 },
			["HindPaw{S}"] = { 10, 0, 0 },
		},
	},
	casts = {
		MistDart = {
			slot = 1,
			lead = "TailArc",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "the fan dips forward over the back and flicks a single pin of vapor",
			},
			windup = {
				TailBase = { 10, 0, 0 },
				TailArc = { 8, 0, 0 },
				Head = { -8, 0, 0 },
			},
			follow = {
				TailBase = { -14, 0, 0 },
				TailArc = { -18, 0, 0 },
				["TailFan{S}"] = { -8, 0, 0 },
				Head = { 6, 0, 0 },
			},
			body = {
				windup = { 0, -0.06, 0.1 },
				follow = { 0, 0.04, -0.12 },
			},
		},
		VaporCloak = {
			slot = 2,
			lead = "TailFan{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "both lobes peel apart and sweep forward over the lane",
			},
			windup = {
				TailBase = { 14, 0, 0 },
				TailArc = { 6, 0, 0 },
				["TailFan{S}"] = { 10, 0, -8 },
				["Front{S}"] = { -8, 0, 0 },
			},
			follow = {
				TailBase = { -12, 0, 0 },
				TailArc = { -14, 0, 0 },
				["TailFan{S}"] = { -14, 0, 22 },
				Head = { -10, 0, 0 },
			},
			body = {
				windup = { 0, -0.12, 0.12 },
				follow = { 0, 0.02, -0.1 },
			},
		},
		CondensationTrap = {
			slot = 3,
			lead = "TailBase",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "the lobes close and the tail settles down behind the back",
			},
			windup = {
				TailBase = { -8, 0, 0 },
				["TailFan{S}"] = { 0, 0, 16 },
				Head = { 8, 0, 0 },
			},
			follow = {
				TailBase = { 22, 0, 0 },
				TailArc = { 16, 0, 0 },
				["TailFan{S}"] = { 6, 0, -8 },
				Head = { -14, 0, 0 },
			},
			body = {
				windup = { 0, 0.08, 0 },
				follow = { 0, -0.2, 0 },
			},
		},
		TailwindInversion = {
			slot = 4,
			lead = "TailFanL",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "the two lobes turn against each other and pull back across the fan",
			},
			windup = {
				TailFanL = { -14, 22, 6 },
				TailFanR = { 12, 18, 4 },
				TailBase = { 0, 16, 0 },
				Head = { 0, -12, 0 },
			},
			follow = {
				TailFanL = { 14, -24, 0 },
				TailFanR = { -14, -20, 8 },
				TailBase = { 0, -18, 0 },
				Head = { 0, 10, 0 },
			},
			body = {
				windup = { 0, -0.06, -0.1 },
				follow = { 0, 0.04, 0.14 },
			},
		},
		ClosedWeather = {
			slot = 5,
			lead = "TailBase",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rears the fan high and wide, then presses the dome down",
			},
			windup = {
				TailBase = { -10, 0, 0 },
				TailArc = { -8, 0, 0 },
				["TailFan{S}"] = { 6, 0, 24 },
				Head = { 14, 0, 0 },
				["Hind{S}"] = { 10, 0, 0 },
				["HindLower{S}"] = { -14, 0, 0 },
			},
			follow = {
				TailBase = { 16, 0, 0 },
				TailArc = { 12, 0, 0 },
				["TailFan{S}"] = { -8, 0, 10 },
				Head = { -18, 0, 0 },
				["Front{S}"] = { 10, 0, 0 },
			},
			body = {
				windup = { 0, 0.18, 0.1 },
				follow = { 0, -0.22, -0.06 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip", "TailFanL", "TailFanR" },
	rig = "MistcloakRig",
}
