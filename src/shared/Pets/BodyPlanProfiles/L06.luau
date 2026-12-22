return {
	kind = "quadruped_jointed",
	note = "L06 Belltusk heavy armored boar motion profile. Shoulders load and drive tusk/brass impact casts.",
	lead_joint = "Head",
	cycle = {
		idle_s = 1.0,
		travel_s = 0.56,
	},
	breath = {
		amp = 0.03,
		period_s = 2.6,
	},
	bob = {
		travel = 0.04,
	},
	gait = {
		front_swing_deg = 14.0,
		hind_swing_deg = 12.0,
		front_lower_flex_deg = 15.5,
		front_paw_flex_deg = 0.0,
		front_toe_off_deg = 0.0,
		hind_lower_flex_deg = 30.0,
		hind_paw_flex_deg = 0.0,
		hind_toe_off_deg = -19.5,
		front_stance_comp = 1.4,
		hind_stance_comp = 0.0,
		paw_flat = 1.0,
	},
	secondary = { {
			bone = "Body",
			angles = { 0, 0, 2.0 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Head",
			angles = { -3, 0, 0 },
			source = "travel",
		}, {
			bone = "Head",
			angles = { 2.5, 0, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 0, 10, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailArc",
			angles = { 0, 8, 0 },
			source = "step",
			mirror = false,
		} },
	turn = {
		style = "head_first",
		full_rate = 2.6,
		lean_deg = 7,
		head_lead_deg = 16,
		tail_counter_deg = 12,
	},
	idle_accent = {
		name = "tusk snort paw",
		period_s = 6.5,
		delay_s = 2.6,
		duration_s = 1.4,
		pose = {
			Head = { -12, 8, 0 },
			FrontR = { 18, 0, 0 },
			FrontLowerR = { 14, 0, 0 },
		},
	},
	recovery = {
		body_drop = 0.55,
		breath_amp = 0.028,
		breath_period_s = 3.0,
		pose = {
			Head = { -10, 4, 0 },
			["Front{S}"] = { 22, 0, 0 },
			["FrontLower{S}"] = { 18, 0, 0 },
			["FrontPaw{S}"] = { -40, 0, 0 },
			["HindLower{S}"] = { -36, 0, 0 },
			["HindPaw{S}"] = { 36, 0, 0 },
		},
	},
	casts = {
		L06TuskKnock = {
			slot = 1,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "M1 Tusk knock: dip shoulder and snout then hook upward with tusks",
			},
			windup = {
				Body = { -8, -6, 0 },
				Head = { -16, -8, 0 },
				["Front{S}"] = { 10, 0, 0 },
			},
			follow = {
				Body = { 8, 8, 0 },
				Head = { 20, 10, 0 },
				["Front{S}"] = { -12, 0, 0 },
			},
		},
		L06GiltRam = {
			slot = 2,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "E Gilt ram: crouch low into brass shoulder then drive full mass forward",
			},
			windup = {
				Body = { -12, 0, 0 },
				Head = { -14, 0, 0 },
				["Front{S}"] = { 20, 0, 0 },
				["Hind{S}"] = { 16, 0, 0 },
			},
			follow = {
				Body = { 12, 0, 0 },
				Head = { 10, 0, 0 },
				["Front{S}"] = { -22, 0, 0 },
				["Hind{S}"] = { -18, 0, 0 },
			},
		},
		L06ShoulderCheck = {
			slot = 3,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "F Shoulder check: brace shoulder right then snap left in circular shock rebound",
			},
			windup = {
				Body = { 4, -14, -10 },
				Head = { -4, 10, -6 },
				FrontR = { 16, 0, 0 },
			},
			follow = {
				Body = { -6, 16, 10 },
				Head = { 6, -12, 6 },
				FrontL = { -18, 0, 0 },
			},
		},
		L06LoadTransfer = {
			slot = 4,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "R Load transfer: roll weight outer-to-inner tusk sweeping impulse across fan",
			},
			windup = {
				Body = { 4, 12, 8 },
				Head = { -10, 18, 10 },
				FrontL = { 18, 0, 0 },
			},
			follow = {
				Body = { -4, -14, -8 },
				Head = { 14, -20, -10 },
				FrontR = { -18, 0, 0 },
			},
		},
		L06LastButtress = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "Q Last buttress: deep braced shoulder hold then explosive double-front lunge",
			},
			windup = {
				Body = { -14, 0, 0 },
				Head = { -18, 0, 0 },
				["Front{S}"] = { 24, 0, 0 },
				["FrontLower{S}"] = { 18, 0, 0 },
				["Hind{S}"] = { 18, 0, 0 },
			},
			follow = {
				Body = { 16, 0, 0 },
				Head = { 18, 0, 0 },
				["Front{S}"] = { -26, 0, 0 },
				["FrontLower{S}"] = { -12, 0, 0 },
				["Hind{S}"] = { -16, 0, 0 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "BelltuskRig",
}
