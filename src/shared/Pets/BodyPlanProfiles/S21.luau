return {
	kind = "quadruped_jointed",
	note = "Batch b04. Minimal distinct cast entries only (abilities belong to the ability overhaul). The stone forepaws lead every cast.",
	lead_joint = "FrontR",
	cycle = {
		idle_s = 0.9,
		travel_s = 0.56,
	},
	breath = {
		amp = 0.03,
		period_s = 3.0,
	},
	bob = {
		travel = 0.14,
	},
	gait = {
		front_swing_deg = 20.0,
		hind_swing_deg = 14.0,
		front_lower_flex_deg = 17.5,
		front_paw_flex_deg = -8.0,
		front_toe_off_deg = 18.0,
		hind_lower_flex_deg = 0,
		hind_paw_flex_deg = 0.0,
		hind_toe_off_deg = 0.0,
		front_stance_comp = 1.9,
		hind_stance_comp = 0,
		paw_flat = 0.5,
	},
	secondary = { {
			bone = "Body",
			angles = { 0, 0, 3.5 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Body",
			angles = { 0, 2.5, 0 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Head",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "Head",
			angles = { 0, -3, -3 },
			source = "step",
			mirror = false,
		}, {
			bone = "Head",
			angles = { -4, 0, 0 },
			source = "travel",
		} },
	secondary_note = "Short deliberate steps: the compact mass rolls over each stone forepaw, the rump sways across the feet and the nose carries low.",
	turn = {
		style = "head_first",
		full_rate = 2.8,
		lean_deg = 6,
		head_lead_deg = 12,
		tail_counter_deg = 0,
	},
	idle_accent = {
		name = "palm lean",
		period_s = 6.0,
		delay_s = 2.5,
		duration_s = 1.4,
		pose = {
			Head = { -12, 8, 0 },
			FrontL = { 10, 0, 0 },
			FrontLowerL = { 14, 0, 0 },
			FrontPawL = { -22, 0, 0 },
		},
	},
	recovery = {
		body_drop = 0.85,
		breath_amp = 0.03,
		breath_period_s = 3.4,
		pose = {
			Head = { -6, 10, 0 },
			["Front{S}"] = { 35, 0, 0 },
			["FrontLower{S}"] = { 10, 0, 0 },
			["FrontPaw{S}"] = { -45, 0, 0 },
			["Hind{S}"] = { 66, 0, 0 },
			["HindPaw{S}"] = { -66, 0, 0 },
		},
	},
	casts = {
		S21BasaltJab = {
			slot = 1,
			lead = "FrontR",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "right knuckle draws back and drives forward low",
			},
			windup = {
				FrontR = { -22, 0, 0 },
				FrontLowerR = { 20, 0, 0 },
				Head = { -4, 8, 0 },
			},
			follow = {
				FrontR = { 28, 0, 0 },
				FrontLowerR = { -12, 0, 0 },
				Head = { 2, -8, 0 },
			},
			body = {
				windup = { 0, -0.1, 0.18 },
				follow = { 0, -0.05, -0.3 },
			},
		},
		S21CragPress = {
			slot = 2,
			lead = "Front{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "chest sinks, both knuckles push forward and up",
			},
			windup = {
				["Front{S}"] = { 16, 0, 0 },
				["FrontLower{S}"] = { 22, 0, 0 },
				["FrontPaw{S}"] = { -20, 0, 0 },
				Head = { -14, 0, 0 },
			},
			follow = {
				["Front{S}"] = { -8, 0, 0 },
				Head = { 10, 0, 0 },
				Body = { 6, 0, 0 },
			},
			body = {
				windup = { 0, -0.3, 0.12 },
				follow = { 0, 0.08, -0.35 },
			},
		},
		S21LoadPoint = {
			slot = 3,
			lead = "Front{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "forepaws spread wide, then squeeze inward",
			},
			windup = {
				["Front{S}"] = { 6, 0, -14 },
				["FrontLower{S}"] = { 12, 0, 0 },
				Head = { -10, 0, 0 },
			},
			follow = {
				["Front{S}"] = { 2, 0, 10 },
				Head = { 10, 0, 0 },
			},
			body = {
				windup = { 0, -0.22, 0 },
				follow = { 0, 0.02, -0.08 },
			},
		},
		S21ShearBed = {
			slot = 4,
			lead = "FrontL",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "one paw braces forward while the other drags across",
			},
			windup = {
				FrontL = { 26, 0, 0 },
				FrontR = { -6, 0, -16 },
				Body = { 0, 10, 0 },
				Head = { 0, -14, 0 },
			},
			follow = {
				FrontL = { -10, 0, 0 },
				FrontR = { 14, 0, 16 },
				Body = { 0, -12, 0 },
				Head = { 0, 14, 0 },
			},
			body = {
				windup = { 0, -0.12, 0.1 },
				follow = { 0, -0.08, -0.15 },
			},
		},
		S21MountainRelease = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "hips and shoulders sink, then heave up",
			},
			windup = {
				["Front{S}"] = { -12, 0, -6 },
				["Hind{S}"] = { 16, 0, 0 },
				["HindPaw{S}"] = { -16, 0, 0 },
				Head = { -18, 0, 0 },
			},
			follow = {
				["Front{S}"] = { 18, 0, 6 },
				Head = { 14, 0, 0 },
				Body = { -8, 0, 0 },
			},
			body = {
				windup = { 0, -0.38, 0.1 },
				follow = { 0, 0.3, -0.12 },
			},
		},
	},
	gait_note = "Per-species keys from the paw-height sweep (pet-forge/S21/scripts/gait_sweep.py, bob 0.14). hind_lower_flex_deg and hind_stance_comp must stay explicit 0: the Luau falls back to -42 and 1.6 when they are missing, which sinks the two-segment hind paws.",
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindPawL", "HindR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "CragfistRig",
}
