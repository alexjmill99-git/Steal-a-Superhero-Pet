return {
	kind = "quadruped_jointed",
	note = "Batch b03. Minimal distinct cast entries only (abilities belong to the ability overhaul).",
	lead_joint = "TailBase",
	cycle = {
		idle_s = 0.72,
		travel_s = 0.52,
	},
	breath = {
		amp = 0.022,
		period_s = 2.5,
	},
	bob = {
		travel = 0.08,
	},
	springs = {
		["Ear{S}"] = 12,
		TailArc = 11,
		TailTip = 8,
	},
	gait = {
		front_swing_deg = 24,
		hind_swing_deg = 22,
		front_lower_flex_deg = 28,
		front_paw_flex_deg = -8,
		front_toe_off_deg = -8,
		hind_lower_flex_deg = -42,
		hind_paw_flex_deg = 16,
		hind_toe_off_deg = -8,
		front_stance_comp = 1.6,
		hind_stance_comp = 1.0,
		paw_flat = 1.0,
	},
	secondary = { {
			bone = "EarL",
			angles = { 0, -10, 0 },
			source = "listen",
		}, {
			bone = "Ear{S}",
			angles = { 0, -16, 0 },
			source = "turn",
			mirror = false,
		}, {
			bone = "Ear{S}",
			angles = { 10, 0, 0 },
			source = "travel",
		}, {
			bone = "TailBase",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 0, 7, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailArc",
			angles = { 0, 5, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailTip",
			angles = { 0, -9, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailBase",
			angles = { -7, 0, 0 },
			source = "travel",
		}, {
			bone = "Head",
			angles = { 2, 0, 0 },
			source = "listen",
		} },
	secondary_note = "Level head in a diagonal trot; the brush swings slowly from its base and the tip lags furthest; ears fold back at speed and aim into turns.",
	turn = {
		style = "head_first",
		full_rate = 3,
		lean_deg = 8,
		head_lead_deg = 14,
		tail_counter_deg = 22,
	},
	idle_accent = {
		name = "snow sniff",
		period_s = 6,
		delay_s = 2.5,
		duration_s = 1.1,
		pose = {
			Head = { 16, 6, 0 },
			EarL = { -8, 24, 0 },
			TailBase = { 0, 20, 0 },
			TailTip = { -8, 18, 0 },
		},
	},
	recovery = {
		body_drop = 0.3,
		breath_amp = 0.026,
		breath_period_s = 2.8,
		pose = {
			Head = { -12, 14, 0 },
			["Ear{S}"] = { 14, 0, 0 },
			["Front{S}"] = { 44, 0, 0 },
			["FrontLower{S}"] = { -15, 0, 0 },
			["FrontPaw{S}"] = { 18, 0, 0 },
			["Hind{S}"] = { 40, 0, 0 },
			["HindLower{S}"] = { -42, 0, 0 },
			["HindPaw{S}"] = { 5, 0, 0 },
			TailBase = { 6, 34, 0 },
			TailArc = { 0, 24, 0 },
			TailTip = { 0, 20, 0 },
		},
	},
	casts = {
		FrostFang = {
			slot = 1,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "muzzle draws back and breathes forward",
			},
			windup = {
				Head = { 12, 0, 0 },
				TailBase = { -10, 20, 0 },
				["Ear{S}"] = { 14, 0, 0 },
			},
			follow = {
				Head = { -8, 0, 0 },
				TailBase = { 6, -10, 0 },
				["Ear{S}"] = { -6, 0, 0 },
			},
			body = {
				windup = { 0, -0.05, 0.14 },
				follow = { 0, 0.02, -0.2 },
			},
		},
		GlacierVeil = {
			slot = 2,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "nose lifts high and sweeps the curtain down",
			},
			windup = {
				Head = { 30, 0, 0 },
				["Front{S}"] = { -6, 0, 0 },
				TailBase = { -22, 0, 0 },
			},
			follow = {
				Head = { -14, 0, 0 },
				TailBase = { 10, 0, 0 },
			},
			body = {
				windup = { 0, 0.08, 0.1 },
				follow = { 0, -0.1, -0.08 },
			},
		},
		ColdSink = {
			slot = 3,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "crouches and draws the heat back to the muzzle",
			},
			windup = {
				Head = { -14, 0, 0 },
				["Front{S}"] = { 18, 0, 0 },
				["FrontLower{S}"] = { -10, 0, 0 },
				TailBase = { -14, -20, 0 },
			},
			follow = {
				Head = { 8, 0, 0 },
				["Ear{S}"] = { 18, 0, 0 },
				TailBase = { -18, 20, 0 },
			},
			body = {
				windup = { 0, -0.18, -0.08 },
				follow = { 0, -0.1, 0.18 },
			},
		},
		WhiteBreath = {
			slot = 4,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "head sweeps from one edge of the fan to the other",
			},
			windup = {
				Head = { 4, 28, 0 },
				TailBase = { 0, -18, 0 },
			},
			follow = {
				Head = { -4, -28, 0 },
				TailBase = { 0, 18, 0 },
			},
			body = {
				windup = { 0, -0.06, 0.08 },
				follow = { 0, 0, -0.12 },
			},
		},
		HeatEclipse = {
			slot = 5,
			lead = "TailBase",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "chest draws in, then ruff and brush flare",
			},
			windup = {
				Head = { 26, 0, 0 },
				["Front{S}"] = { 10, 0, 0 },
				["Hind{S}"] = { 14, 0, 0 },
				["HindLower{S}"] = { -18, 0, 0 },
				TailBase = { 16, 0, 0 },
				["Ear{S}"] = { 20, 0, 0 },
			},
			follow = {
				Head = { -6, 0, 0 },
				TailBase = { -30, 0, 0 },
				TailArc = { -18, 0, 0 },
				TailTip = { -14, 0, 0 },
				["Ear{S}"] = { -10, 0, 0 },
			},
			body = {
				windup = { 0, -0.2, 0.12 },
				follow = { 0, 0.18, -0.06 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip", "EarL", "EarR" },
	rig = "FrostveilRig",
}
