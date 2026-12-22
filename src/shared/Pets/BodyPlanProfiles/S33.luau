return {
	kind = "quadruped_jointed",
	note = "Batch b05 canary. Minimal distinct cast entries only (abilities belong to the ability overhaul). The stone shell and cairn are rigid on Body; every pose angle stays inside the template deform extremes. Tuck sits at the edge of the gate (1.985% of 2.0%), so keep casts and recovery well inside it.",
	lead_joint = "Head",
	cycle = {
		idle_s = 1.3,
		travel_s = 0.95,
	},
	breath = {
		amp = 0.02,
		period_s = 3.8,
	},
	bob = {
		travel = 0.04,
	},
	gait = {
		front_swing_deg = 8.0,
		hind_swing_deg = 7.0,
		front_lower_flex_deg = 4.0,
		front_paw_flex_deg = 0.0,
		front_toe_off_deg = -8,
		hind_lower_flex_deg = 15.0,
		hind_paw_flex_deg = -16.0,
		hind_toe_off_deg = -1.5,
		front_stance_comp = 0,
		hind_stance_comp = 2.4,
		paw_flat = 1.0,
	},
	gait_note = "S33 paw-height sweep (D:/Roblox/SuperheroPets/pet-forge/S33/gait-search-8-7.json, bob 0.04): template defaults sank swinging feet 0.11..0.25 and planted feet 0.06..0.12; 13/12 degree strides still sank 0.07..0.10 (the elephantine columns are long, hip height 2.4 studs). Short 8/7 degree strides with these keys keep every swinging and planted foot within 0.05 below the floor (worst -0.049) and at most 0.19 above it. Play gate fix: front_lower_flex_deg 0.5 left FrontLowerL/R static (0.49 deg range, bones_move FAIL); 4.0 keeps every foot within -0.044 below the floor (gait_eval.py, bob 0.04).",
	secondary = { {
			bone = "Body",
			angles = { 0, 0, 1.5 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Head",
			angles = { 4, 0, 0 },
			source = "listen",
		}, {
			bone = "Head",
			angles = { 0, 4, 0 },
			source = "step",
			mirror = false,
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
			angles = { 0, 10, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailBase",
			angles = { -5, 0, 0 },
			source = "travel",
		} },
	secondary_note = "The stone shell barely rolls with each heavy step; the neck counter-sways slowly and carries low at speed; the short tail ticks.",
	turn = {
		style = "head_first",
		full_rate = 1.8,
		lean_deg = 3,
		head_lead_deg = 16,
		tail_counter_deg = 8,
	},
	idle_accent = {
		name = "neck lift",
		period_s = 8.0,
		delay_s = 3.0,
		duration_s = 1.8,
		pose = {
			Head = { 12, -16, 0 },
			TailBase = { -6, 12, 0 },
		},
	},
	recovery = {
		body_drop = 0.05,
		breath_amp = 0.012,
		breath_period_s = 4.2,
		pose = {
			Head = { -14, 10, 0 },
			TailBase = { 8, 10, 0 },
			["Front{S}"] = { 10, 0, 0 },
			["FrontLower{S}"] = { 30, 0, 0 },
			["FrontPaw{S}"] = { -30, 0, 0 },
		},
		note = "recovery_search (rec_small.py): feet at +0.03/+0.07 front, -0.05 hind; the long columns leave no deeper crouch within [-0.05, +0.07]; the head draws in and lowers",
	},
	casts = {
		S33ScuteDrive = {
			slot = 1,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "draws the head back under the lip, then the shell leans forward and presses the lowest stone out",
			},
			windup = {
				Head = { -10, 0, 0 },
				Body = { -3, 0, 0 },
				["Front{S}"] = { 8, 0, 0 },
			},
			follow = {
				Head = { 10, 0, 0 },
				Body = { 4, 0, 0 },
				["Front{S}"] = { -6, 0, 0 },
			},
			body = {
				windup = { 0, -0.06, 0.18 },
				follow = { 0, 0.04, -0.35 },
			},
		},
		S33CairnCircle = {
			slot = 2,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "braces all four columns wide and lifts the cairn while the neck rises to watch the orbit",
			},
			windup = {
				Head = { -8, 0, 0 },
				["Front{S}"] = { -6, 0, -8 },
				["Hind{S}"] = { 6, 0, -8 },
				TailBase = { 6, 0, 0 },
			},
			follow = {
				Head = { 14, 0, 0 },
				Body = { 5, 0, 0 },
				["Front{S}"] = { 4, 0, 4 },
				["Hind{S}"] = { -4, 0, 4 },
			},
			body = {
				windup = { 0, -0.14, 0.04 },
				follow = { 0, 0.18, -0.06 },
			},
		},
		S33Counterweight = {
			slot = 3,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rocks the rear stone up, then drops the shoulders to slide a plane down the lane",
			},
			windup = {
				Head = { 8, 0, 0 },
				Body = { 6, 0, 0 },
				["Hind{S}"] = { -8, 0, 0 },
				TailBase = { -8, 0, 0 },
			},
			follow = {
				Head = { -8, 0, 0 },
				Body = { -6, 0, 0 },
				["Front{S}"] = { 8, 0, 0 },
				TailBase = { 8, 0, 0 },
			},
			body = {
				windup = { 0, 0.08, 0.1 },
				follow = { 0, -0.1, -0.4 },
			},
		},
		S33StackCollapse = {
			slot = 4,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rises on straight legs, then drops the whole stack and the shoulders in three heavy beats",
			},
			windup = {
				Head = { 12, 0, 0 },
				Body = { 4, 0, 0 },
				["Front{S}"] = { 4, 0, 4 },
				["Hind{S}"] = { -4, 0, 4 },
			},
			follow = {
				Head = { -12, 0, 0 },
				Body = { -6, 0, 0 },
				["Front{S}"] = { 6, 0, -8 },
				["Hind{S}"] = { -6, 0, -8 },
				TailBase = { 10, 0, 0 },
			},
			body = {
				windup = { 0, 0.16, 0.0 },
				follow = { 0, -0.28, -0.12 },
			},
		},
		S33UnbalancedOrbit = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "tilts the whole cairn sideways and sways against it as the stones leave orbit",
			},
			windup = {
				Body = { 0, 0, 7 },
				Head = { 0, -10, 0 },
				TailBase = { 0, 12, 0 },
			},
			follow = {
				Body = { 0, 0, -7 },
				Head = { 0, 10, 0 },
				TailBase = { 0, -12, 0 },
			},
			body = {
				windup = { 0.14, -0.04, 0 },
				follow = { -0.14, 0.04, -0.1 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "CairnshellRig",
}
