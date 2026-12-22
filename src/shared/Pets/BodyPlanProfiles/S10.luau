return {
	kind = "quadruped_jointed",
	note = "Batch b03. Minimal distinct cast entries only (abilities belong to the ability overhaul).",
	lead_joint = "QuillBankCore",
	cycle = {
		idle_s = 0.8,
		travel_s = 0.46,
	},
	breath = {
		amp = 0.026,
		period_s = 2.6,
	},
	bob = {
		travel = 0.06,
	},
	springs = {
		QuillBankL = 11,
		QuillBankR = 11,
		QuillBankCore = 16,
	},
	gait = {
		front_swing_deg = 24,
		hind_swing_deg = 22,
		front_lower_flex_deg = 28,
		front_paw_flex_deg = -8,
		front_toe_off_deg = -8,
		hind_lower_flex_deg = -20,
		hind_paw_flex_deg = 10,
		hind_toe_off_deg = -14,
		front_stance_comp = 1.6,
		hind_stance_comp = 0.2,
		paw_flat = 1.0,
	},
	secondary = { {
			bone = "QuillBankCore",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "QuillBank{S}",
			angles = { 0, 0, 4 },
			source = "listen",
		}, {
			bone = "QuillBank{S}",
			angles = { 0, 6, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "QuillBankCore",
			angles = { -3, 0, 0 },
			source = "travel",
		}, {
			bone = "Head",
			angles = { 3, 0, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 0, 8, 0 },
			source = "step",
			mirror = false,
		} },
	secondary_note = "Outer quills follow the shuffle during travel. Breathing and the independent three-bank ruffle keep the fan active at rest.",
	turn = {
		style = "head_first",
		full_rate = 3,
		lean_deg = 6,
		head_lead_deg = 15,
		tail_counter_deg = 10,
	},
	idle_accent = {
		name = "quill ruffle",
		period_s = 6.5,
		delay_s = 3,
		duration_s = 1.0,
		pose = {
			QuillBankL = { -6, 0, 10 },
			QuillBankR = { -2, 0, -4 },
			QuillBankCore = { -8, 0, 0 },
			Head = { 4, -8, 0 },
		},
	},
	recovery = {
		body_drop = 0.22,
		breath_amp = 0.024,
		breath_period_s = 3.0,
		pose = {
			Head = { -14, 0, 0 },
			["QuillBank{S}"] = { 4, 0, -12 },
			QuillBankCore = { 8, 0, 0 },
			["Front{S}"] = { 28, 0, 0 },
			["FrontLower{S}"] = { -30, 0, 0 },
			["Hind{S}"] = { 28, 0, 0 },
			["HindLower{S}"] = { -30, 0, 0 },
		},
	},
	casts = {
		StaticQuill = {
			slot = 1,
			lead = "QuillBankCore",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "outer quills charge then snap",
			},
			windup = {
				["QuillBank{S}"] = { 0, 0, -10 },
				Head = { -8, 0, 0 },
			},
			follow = {
				["QuillBank{S}"] = { 0, 0, 16 },
				QuillBankCore = { -8, 0, 0 },
				Head = { 4, 0, 0 },
			},
			body = {
				windup = { 0, -0.08, 0 },
				follow = { 0, 0.05, -0.08 },
			},
		},
		ArcVolley = {
			slot = 2,
			lead = "QuillBankCore",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "banks rake forward along the lane",
			},
			windup = {
				["QuillBank{S}"] = { 12, 0, 0 },
				QuillBankCore = { 14, 0, 0 },
				Head = { -10, 0, 0 },
			},
			follow = {
				["QuillBank{S}"] = { -18, 0, 0 },
				QuillBankCore = { -20, 0, 0 },
				Head = { 8, 0, 0 },
			},
			body = {
				windup = { 0, -0.1, 0.12 },
				follow = { 0, 0, -0.18 },
			},
		},
		InductionBed = {
			slot = 3,
			lead = "QuillBankL",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "outer banks alternate",
			},
			windup = {
				QuillBankL = { 0, 0, 18 },
				QuillBankR = { 0, 0, 10 },
				Head = { -6, 0, 0 },
			},
			follow = {
				QuillBankL = { 0, 0, -12 },
				QuillBankR = { 0, 0, -20 },
				Head = { 6, 0, 0 },
			},
			body = {
				windup = { 0, -0.06, 0 },
				follow = { 0, 0.08, 0 },
			},
		},
		OpposedPoles = {
			slot = 4,
			lead = "QuillBankR",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "banks open out then rotate to the centre",
			},
			windup = {
				QuillBankL = { 0, -18, 14 },
				QuillBankR = { 0, -18, 14 },
			},
			follow = {
				QuillBankL = { 0, 20, -10 },
				QuillBankR = { 0, 20, -10 },
				Head = { -10, 0, 0 },
			},
			body = {
				windup = { 0, -0.12, 0.06 },
				follow = { 0, -0.02, -0.1 },
			},
		},
		FaradayFan = {
			slot = 5,
			lead = "QuillBankCore",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "wide fan raised in three banks, feet braced",
			},
			windup = {
				["Front{S}"] = { 10, 0, 0 },
				["Hind{S}"] = { 8, 0, 0 },
				["QuillBank{S}"] = { 14, 0, 8 },
				QuillBankCore = { 16, 0, 0 },
				Head = { -16, 0, 0 },
			},
			follow = {
				["QuillBank{S}"] = { -10, 0, 20 },
				QuillBankCore = { -18, 0, 0 },
				Head = { 10, 0, 0 },
			},
			body = {
				windup = { 0, -0.22, 0 },
				follow = { 0, 0.16, 0 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip", "QuillBankL", "QuillBankR", "QuillBankCore" },
	rig = "VoltquillRig",
}
