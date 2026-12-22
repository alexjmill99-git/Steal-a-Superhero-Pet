return {
	kind = "quadruped_jointed",
	note = "Batch b04. Minimal distinct cast entries only (abilities belong to the ability overhaul). The swept horns lead every cast.",
	lead_joint = "Head",
	cycle = {
		idle_s = 0.8,
		travel_s = 0.5,
	},
	breath = {
		amp = 0.025,
		period_s = 2.3,
	},
	bob = {
		travel = 0.06,
	},
	gait = {
		front_swing_deg = 14.0,
		hind_swing_deg = 12.0,
		front_lower_flex_deg = 10.0,
		front_paw_flex_deg = 16.0,
		front_toe_off_deg = -8.0,
		hind_lower_flex_deg = -26.0,
		hind_paw_flex_deg = 8.0,
		hind_toe_off_deg = -8.0,
		front_stance_comp = 0.0,
		hind_stance_comp = 0.6,
		paw_flat = 0.5,
	},
	gait_note = "Per-species keys from the paw-height sweep (pet-forge/S20/scripts/gait_eval.py, bob 0.06): swinging hooves +0.044..+0.44, planted hooves -0.016..+0.079 studs. The template defaults left planted hooves floating to +0.35.",
	secondary = { {
			bone = "Body",
			angles = { 0, 0, 2.5 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Head",
			angles = { 4.0, 0, 0 },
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
			angles = { 0, 22, 0 },
			source = "step",
			mirror = false,
		}, {
			bone = "TailBase",
			angles = { 14, 0, 0 },
			source = "listen",
		}, {
			bone = "TailArc",
			angles = { 0, 16, 0 },
			source = "listen",
		}, {
			bone = "TailBase",
			angles = { 10, 0, 0 },
			source = "travel",
		} },
	secondary_note = "A light, springy trot: the long legs flick from the hock, the horns steady and sway against the stride, and the tail flicks.",
	turn = {
		style = "head_first",
		full_rate = 3.0,
		lean_deg = 5,
		head_lead_deg = 18,
		tail_counter_deg = 20,
	},
	idle_accent = {
		name = "wind test and hoof tap",
		period_s = 5.8,
		delay_s = 2.4,
		duration_s = 1.4,
		pose = {
			Head = { 10, 20, 12 },
			FrontR = { 10, 0, 0 },
			FrontPawR = { -24, 0, 0 },
			TailBase = { 0, 20, 0 },
		},
	},
	recovery = {
		body_drop = 1.0,
		breath_amp = 0.03,
		breath_period_s = 3.2,
		pose = {
			Head = { -4, 12, 0 },
			["Front{S}"] = { 40, 0, 0 },
			["FrontLower{S}"] = { 35, 0, 0 },
			["FrontPaw{S}"] = { -45, 0, 0 },
			["Hind{S}"] = { -20, 0, 0 },
			["HindLower{S}"] = { -30, 0, 0 },
			["HindPaw{S}"] = { 50, 0, 0 },
		},
	},
	recovery_note = "Folded rest from a recovery search limited to milder folds (S20/scripts/recovery_search_mild.py, drop 1.0; deeper lie-downs failed the deform limit: drop 2.1 p99 1.909 / 3.28%, drop 1.35 1.773 / 2.317%): hooves -0.04..+0.01, belly 1.19 studs, a low braced crouch.",
	casts = {
		S20RainStride = {
			slot = 1,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "horns dip to one side and comb across the fan",
			},
			windup = {
				Head = { -20, 24, 10 },
				FrontL = { -10, 0, 0 },
			},
			follow = {
				Head = { -12, -28, -10 },
				FrontR = { 18, 0, 0 },
			},
			body = {
				windup = { 0, -0.12, 0.2 },
				follow = { 0, -0.05, -0.35 },
			},
		},
		S20MonsoonSpindle = {
			slot = 2,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "head circles to wind the rain curtain, then rolls it down the lane",
			},
			windup = {
				Head = { 14, 6, 24 },
				Body = { 0, 0, -5 },
			},
			follow = {
				Head = { -24, -4, -22 },
				Body = { 0, 0, 6 },
				["Front{S}"] = { 10, 0, 0 },
			},
			body = {
				windup = { 0, 0.05, 0.18 },
				follow = { 0, -0.2, -0.4 },
			},
		},
		S20CloudburstStep = {
			slot = 3,
			lead = "FrontR",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "right forehoof lifts high, then plants hard as the head drops",
			},
			windup = {
				FrontR = { 34, 0, 0 },
				FrontLowerR = { 20, 0, 0 },
				FrontPawR = { -50, 0, 0 },
				Head = { 12, -6, 0 },
			},
			follow = {
				FrontR = { -6, 0, 0 },
				Head = { -22, 0, 0 },
			},
			body = {
				windup = { 0, 0.15, 0.12 },
				follow = { 0, -0.3, -0.1 },
			},
		},
		S20CrossingSqualls = {
			slot = 4,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "horns slash on one diagonal, then the other",
			},
			windup = {
				Head = { 8, 30, 18 },
				Body = { 0, 10, 0 },
				FrontL = { 14, 0, -6 },
			},
			follow = {
				Head = { -10, -30, -18 },
				Body = { 0, -10, 0 },
				FrontR = { 14, 0, 6 },
			},
			body = {
				windup = { 0, 0.0, 0.1 },
				follow = { 0, -0.08, -0.15 },
			},
		},
		S20SeasonBreak = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rears with horns high, then sweeps the head low and wide",
			},
			windup = {
				Body = { 12, 0, 0 },
				Head = { 14, 18, 0 },
				["Front{S}"] = { 30, 0, 0 },
				["FrontPaw{S}"] = { -45, 0, 0 },
				["Hind{S}"] = { -12, 0, 0 },
			},
			follow = {
				Body = { -5, 0, 0 },
				Head = { -24, -26, 0 },
				["Front{S}"] = { 10, 0, 0 },
			},
			body = {
				windup = { 0, 0.45, 0.2 },
				follow = { 0, -0.25, -0.3 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "RainlopeRig",
}
