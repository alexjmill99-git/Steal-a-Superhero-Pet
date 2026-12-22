return {
	kind = "quadruped_jointed",
	note = "Batch b03. Minimal distinct cast entries only (abilities belong to the ability overhaul).",
	lead_joint = "FrontL",
	cycle = {
		idle_s = 0.8,
		travel_s = 0.56,
	},
	breath = {
		amp = 0.025,
		period_s = 2.8,
	},
	bob = {
		travel = 0.07,
	},
	gait = {
		front_swing_deg = 24,
		hind_swing_deg = 22,
		front_lower_flex_deg = 12,
		front_paw_flex_deg = 0,
		front_toe_off_deg = -11,
		hind_lower_flex_deg = -10,
		hind_paw_flex_deg = 1,
		hind_toe_off_deg = -20,
		front_stance_comp = 0.8,
		hind_stance_comp = 0.8,
		paw_flat = 1.0,
	},
	secondary = { {
			bone = "Head",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "Head",
			angles = { -5, 0, 0 },
			source = "travel",
		}, {
			bone = "TailBase",
			angles = { 4, 0, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 0, 9, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailBase",
			angles = { -9, 0, 0 },
			source = "travel",
		} },
	secondary_note = "The head listens at rest and carries low at speed. The short tail wags locally and counters turns.",
	turn = {
		style = "head_first",
		full_rate = 3,
		lean_deg = 7,
		head_lead_deg = 13,
		tail_counter_deg = 14,
	},
	idle_accent = {
		name = "plate rock",
		period_s = 6.5,
		delay_s = 3,
		duration_s = 1.0,
		pose = {
			FrontL = { 14, 0, 0 },
			FrontLowerL = { 22, 0, 0 },
			FrontPawL = { -26, 0, 0 },
			Head = { -8, 8, 0 },
			TailBase = { -8, 12, 0 },
		},
	},
	recovery = {
		body_drop = 0.34,
		breath_amp = 0.028,
		breath_period_s = 3.0,
		pose = {
			TailBase = { 12, 10, 0 },
			Head = { -14, 0, 0 },
			["Front{S}"] = { 31, 0, 0 },
			["FrontLower{S}"] = { 0, 0, 0 },
			["FrontPaw{S}"] = { -4, 0, 0 },
			["Hind{S}"] = { 9, 0, 0 },
			["HindLower{S}"] = { -35, 0, 0 },
			["HindPaw{S}"] = { 21, 0, 0 },
		},
	},
	casts = {
		RivetJab = {
			slot = 1,
			lead = "FrontL",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "left foreplate draws back and snaps out",
			},
			windup = {
				FrontL = { -24, 0, 0 },
				FrontLowerL = { 22, 0, 0 },
				Head = { -8, 6, 0 },
			},
			follow = {
				FrontL = { 30, 0, 0 },
				FrontLowerL = { -14, 0, 0 },
				Head = { 4, -8, 0 },
			},
			body = {
				windup = { 0, -0.08, 0.14 },
				follow = { 0, 0.04, -0.22 },
			},
		},
		PileDriverWave = {
			slot = 2,
			lead = "Front{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rears the forequarters and drives both plates down",
			},
			windup = {
				["Front{S}"] = { 32, 0, 0 },
				["FrontLower{S}"] = { 26, 0, 0 },
				["Hind{S}"] = { -14, 0, 0 },
				Head = { 10, 0, 0 },
				Body = { 12, 0, 0 },
			},
			follow = {
				["Front{S}"] = { -12, 0, 0 },
				Head = { -16, 0, 0 },
				Body = { -7, 0, 0 },
			},
			body = {
				windup = { 0, 0.2, 0.16 },
				follow = { 0, -0.2, -0.14 },
			},
		},
		CatchAndSet = {
			slot = 3,
			lead = "Front{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "plates clamp inward then open",
			},
			windup = {
				["Front{S}"] = { 12, 0, -14 },
				["FrontLower{S}"] = { 14, 0, 0 },
				Head = { -12, 0, 0 },
			},
			follow = {
				["Front{S}"] = { 4, 0, 14 },
				Head = { 6, 0, 0 },
			},
			body = {
				windup = { 0, -0.16, 0 },
				follow = { 0, -0.04, -0.06 },
			},
		},
		ReversePeen = {
			slot = 4,
			lead = "FrontR",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "right plate reaches long and rakes back",
			},
			windup = {
				FrontL = { -8, 0, 0 },
				FrontR = { 34, 0, 0 },
				FrontLowerR = { -10, 0, 0 },
				Head = { 0, -14, 0 },
			},
			follow = {
				FrontR = { -26, 0, 0 },
				FrontLowerR = { 24, 0, 0 },
				Head = { -6, 12, 0 },
			},
			body = {
				windup = { 0, -0.04, -0.14 },
				follow = { 0, -0.1, 0.2 },
			},
		},
		PressureVessel = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "shoulders load low and unload upward",
			},
			windup = {
				["Front{S}"] = { -10, 0, -10 },
				["Hind{S}"] = { 18, 0, 0 },
				["HindLower{S}"] = { -24, 0, 0 },
				Head = { -22, 0, 0 },
			},
			follow = {
				["Front{S}"] = { 8, 0, 12 },
				Head = { 14, 0, 0 },
				Body = { 6, 0, 0 },
			},
			body = {
				windup = { 0, -0.3, 0.06 },
				follow = { 0, 0.22, -0.06 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "RivetclawRig",
}
