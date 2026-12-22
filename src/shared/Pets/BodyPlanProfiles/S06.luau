return {
	kind = "quadruped_jointed",
	note = "Batch b03. Minimal distinct cast entries only (abilities belong to the ability overhaul).",
	lead_joint = "TuningEarL",
	cycle = {
		idle_s = 0.72,
		travel_s = 0.48,
	},
	breath = {
		amp = 0.02,
		period_s = 2.2,
	},
	bob = {
		travel = 0.14,
	},
	springs = {
		["TuningEar{S}"] = 13,
	},
	gait = {
		front_swing_deg = 24,
		hind_swing_deg = 22,
		front_lower_flex_deg = 17.5,
		front_paw_flex_deg = 0,
		front_toe_off_deg = -20,
		hind_lower_flex_deg = -25,
		hind_paw_flex_deg = 0,
		hind_toe_off_deg = 1,
		front_stance_comp = 0.4,
		hind_stance_comp = 0.8,
		paw_flat = 1.0,
	},
	secondary = { {
			bone = "TuningEarL",
			angles = { 0.0, -5.4, 0.0 },
			source = "listen",
		}, {
			bone = "TuningEarR",
			angles = { 0.0, -5.4, 0.0 },
			source = "listen",
		}, {
			bone = "TuningEar{S}",
			angles = { 0.0, -10.8, 0.0 },
			source = "turn",
			mirror = false,
		}, {
			bone = "TuningEar{S}",
			angles = { 3.6, 0.0, 0.0 },
			source = "travel",
		}, {
			bone = "TailBase",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 0, 0, 5 },
			source = "step",
		}, {
			bone = "TailBase",
			angles = { -8, 0, 0 },
			source = "travel",
		}, {
			bone = "TailArc",
			angles = { 0, 8, 0 },
			source = "step",
		}, {
			bone = "Head",
			angles = { 3, 0, 0 },
			source = "step",
		} },
	secondary_note = "TuningEars sweep opposite ways with the listen cycle (one then its partner), aim together into turns and stay level at speed; the brush draws out on travel and sways with the step.",
	turn = {
		style = "head_first",
		full_rate = 3,
		lean_deg = 8,
		head_lead_deg = 14,
		tail_counter_deg = 18,
	},
	idle_accent = {
		name = "radar listen",
		period_s = 6,
		delay_s = 2.5,
		duration_s = 1.0,
		pose = {
			TuningEarL = { -3.6, 15.6, 0.0 },
			TuningEarR = { 6.0, 3.6, 0.0 },
			Head = { 4, 8, 6 },
			TailArc = { -10, 14, 0 },
		},
	},
	recovery = {
		body_drop = 0.3,
		breath_amp = 0.025,
		breath_period_s = 2.6,
		pose = {
			Head = { -14, 0, 0 },
			TuningEarL = { 15.6, 0.0, -8.4 },
			TuningEarR = { 6.0, 0.0, 0.0 },
			["Front{S}"] = { 26, 0, 0 },
			["FrontLower{S}"] = { -30, 0, 0 },
			["Hind{S}"] = { 18, 0, 0 },
			["HindLower{S}"] = { -28, 0, 0 },
			["HindPaw{S}"] = { 10, 0, 0 },
			TailBase = { 12, 20, 0 },
			TailArc = { 0, 20, 0 },
		},
	},
	casts = {
		ForkFlick = {
			slot = 1,
			lead = "TuningEarL",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "one ear angles out, both flick together",
			},
			windup = {
				TuningEarL = { -4.8, 14.4, 0.0 },
				TuningEarR = { 4.8, -3.6, 0.0 },
				Head = { -6, 10, 0 },
			},
			follow = {
				["TuningEar{S}"] = { -14.4, -3.6, 0.0 },
				Head = { 8, -8, 0 },
			},
			body = {
				windup = { 0, -0.08, 0.08 },
				follow = { 0, 0.1, -0.12 },
			},
		},
		TremoloBurst = {
			slot = 2,
			lead = "TuningEar{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "braces load inward and damp",
			},
			windup = {
				["TuningEar{S}"] = { 6.0, -10.8, 0.0 },
				Head = { -10, 0, 0 },
				["Front{S}"] = { -8, 0, 0 },
			},
			follow = {
				["TuningEar{S}"] = { -8.4, 13.2, 0.0 },
				Head = { 6, 0, 0 },
				TailBase = { -14, 0, 0 },
			},
			body = {
				windup = { 0, -0.14, 0.1 },
				follow = { 0, 0.04, 0 },
			},
		},
		SilentInterval = {
			slot = 3,
			lead = "TuningEar{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "both cups held parallel then closed",
			},
			windup = {
				["TuningEar{S}"] = { -2.4, -6.0, 7.2 },
				Head = { -4, 0, 0 },
			},
			follow = {
				["TuningEar{S}"] = { 3.6, 4.8, -8.4 },
				Head = { -12, 0, 0 },
				TailArc = { -12, 0, 0 },
			},
			body = {
				windup = { 0, -0.05, 0 },
				follow = { 0, -0.16, 0 },
			},
		},
		Countertone = {
			slot = 4,
			lead = "TuningEarL",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "near ear forward, far ear back, head crosses",
			},
			windup = {
				TuningEarL = { -15.6, 0.0, 0.0 },
				TuningEarR = { 13.2, 0.0, 0.0 },
				Head = { 0, 18, 0 },
			},
			follow = {
				TuningEarL = { 8.4, 0.0, 0.0 },
				TuningEarR = { -10.8, 0.0, 0.0 },
				Head = { 0, -18, 0 },
				TailBase = { 0, -14, 0 },
			},
			body = {
				windup = { 0, -0.06, 0.1 },
				follow = { 0, 0.06, -0.16 },
			},
		},
		StandingChoir = {
			slot = 5,
			lead = "TuningEar{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "ears lift wide and rock, brush flick resolves",
			},
			windup = {
				["TuningEar{S}"] = { 8.4, 0.0, 13.2 },
				Head = { 10, 0, 0 },
				["Hind{S}"] = { 12, 0, 0 },
				["HindLower{S}"] = { -16, 0, 0 },
			},
			follow = {
				["TuningEar{S}"] = { -7.2, 0.0, -6.0 },
				Head = { -6, 0, 0 },
				TailBase = { -22, 0, 0 },
				TailArc = { -16, 0, 0 },
			},
			body = {
				windup = { 0, -0.2, 0.14 },
				follow = { 0, 0.18, -0.06 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip", "TuningEarL", "TuningEarR" },
	rig = "FennechoRig",
}
