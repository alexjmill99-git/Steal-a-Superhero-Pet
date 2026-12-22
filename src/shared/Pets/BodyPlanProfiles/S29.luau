return {
	kind = "quadruped_jointed",
	note = "Batch b04. Minimal distinct cast entries only (abilities belong to the ability overhaul). The guarded right forepaw leads the claw rakes.",
	lead_joint = "FrontR",
	cycle = {
		idle_s = 0.85,
		travel_s = 0.52,
	},
	breath = {
		amp = 0.03,
		period_s = 2.6,
	},
	bob = {
		travel = 0.05,
	},
	gait = {
		front_swing_deg = 14.0,
		hind_swing_deg = 12.0,
		front_lower_flex_deg = 30.0,
		front_paw_flex_deg = -4.0,
		front_toe_off_deg = 0.0,
		hind_lower_flex_deg = -15.0,
		hind_paw_flex_deg = 12.0,
		hind_toe_off_deg = -6.0,
		front_stance_comp = 2.0,
		hind_stance_comp = 1.0,
		paw_flat = 0.6,
	},
	gait_note = "Per-species keys from the paw-height sweep (pet-forge/S21/scripts/gait_sweep.py on S29/rig.npz, bob 0.05, swing 14/12, paw_flat 0.6): swinging paws +0.04..+0.24, planted paws -0.007..+0.08 studs. Hind paw keys then raised from the sweep values (paw 0, toe -1.5) to 12 / -6 after the first Play gate read the hind paws as still (1.3-1.8 deg). The template defaults left planted paws at -0.07..+0.27.",
	secondary = { {
			bone = "Body",
			angles = { 0, 0, 3.0 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Body",
			angles = { 0, 2.0, 0 },
			source = "stride",
			mirror = false,
		}, {
			bone = "Head",
			angles = { 3.0, 0, 0 },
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
			bone = "TailBase",
			angles = { -8, 0, 0 },
			source = "travel",
		} },
	secondary_note = "A quiet padding stalk: big snow paws lift cleanly at the knee, the head stays low and level and the bobtail flicks.",
	turn = {
		style = "head_first",
		full_rate = 2.8,
		lean_deg = 7,
		head_lead_deg = 18,
		tail_counter_deg = 16,
	},
	idle_accent = {
		name = "paw test and ear flick",
		period_s = 5.6,
		delay_s = 2.3,
		duration_s = 1.4,
		pose = {
			Head = { -8, -14, 6 },
			FrontR = { 22, 0, 0 },
			FrontLowerR = { 20, 0, 0 },
			FrontPawR = { -30, 0, 0 },
			TailBase = { 0, 16, 0 },
		},
	},
	recovery = {
		body_drop = 1.1,
		breath_amp = 0.03,
		breath_period_s = 3.2,
		pose = {
			Head = { -6, 12, 0 },
			["Front{S}"] = { 45, 0, 0 },
			["FrontLower{S}"] = { 15, 0, 0 },
			["FrontPaw{S}"] = { -60, 0, 0 },
			["Hind{S}"] = { -25, 0, 0 },
			["HindLower{S}"] = { -30, 0, 0 },
			["HindPaw{S}"] = { 55, 0, 0 },
		},
	},
	recovery_note = "Folded rest from the milder recovery search (S20/scripts/recovery_search_mild.py on S29/rig.npz, drop 1.1): paws -0.02..+0.02, belly 0.35 studs.",
	casts = {
		S29RimeRake = {
			slot = 1,
			lead = "FrontR",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "guarded right paw draws out and rakes across",
			},
			windup = {
				FrontR = { 20, 0, -18 },
				FrontLowerR = { 20, 0, 0 },
				Head = { -4, 14, 0 },
				Body = { 0, 6, 0 },
			},
			follow = {
				FrontR = { 26, 0, 16 },
				FrontPawR = { -16, 0, 0 },
				Head = { -6, -14, 0 },
				Body = { 0, -8, 0 },
			},
			body = {
				windup = { 0, -0.08, 0.14 },
				follow = { 0, -0.1, -0.3 },
			},
		},
		S29WhiteoutRake = {
			slot = 2,
			lead = "Front{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "low stalking crouch, then both paws fling wide",
			},
			windup = {
				["Front{S}"] = { -14, 0, 0 },
				["FrontLower{S}"] = { 16, 0, 0 },
				Head = { -18, 0, 0 },
			},
			follow = {
				["Front{S}"] = { 30, 0, -16 },
				Head = { 4, 0, 0 },
				TailBase = { 20, 0, 0 },
			},
			body = {
				windup = { 0, -0.45, 0.2 },
				follow = { 0, -0.05, -0.45 },
			},
		},
		S29FalseSpoor = {
			slot = 3,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "looks back over the shoulder and springs the weight backward",
			},
			windup = {
				Head = { -6, 30, 6 },
				Body = { 0, 8, 0 },
				FrontL = { 18, 0, 0 },
			},
			follow = {
				Head = { -10, -8, 0 },
				["Front{S}"] = { 16, 0, 0 },
				["Hind{S}"] = { -14, 0, 0 },
				Body = { 3, -4, 0 },
			},
			body = {
				windup = { 0, -0.2, -0.15 },
				follow = { 0, -0.12, 0.4 },
			},
		},
		S29TwinBlind = {
			slot = 4,
			lead = "Front{S}",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "forepaws open wide, then cross inward",
			},
			windup = {
				["Front{S}"] = { 14, 0, -22 },
				Head = { 10, 0, 0 },
				Body = { 6, 0, 0 },
			},
			follow = {
				["Front{S}"] = { 24, 0, 12 },
				["FrontLower{S}"] = { -10, 0, 0 },
				Head = { -16, 0, 0 },
				Body = { -3, 0, 0 },
			},
			body = {
				windup = { 0, 0.12, 0.1 },
				follow = { 0, -0.18, -0.25 },
			},
		},
		S29VanishingPride = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "rears tall, then drops flat as the head dives",
			},
			windup = {
				Body = { 14, 0, 0 },
				Head = { 16, 0, 0 },
				["Front{S}"] = { 36, 0, 0 },
				["FrontPaw{S}"] = { -30, 0, 0 },
				["Hind{S}"] = { -14, 0, 0 },
			},
			follow = {
				Body = { -4, 0, 0 },
				Head = { -22, 0, 0 },
				["Front{S}"] = { -4, 0, 0 },
				TailBase = { -30, 0, 0 },
			},
			body = {
				windup = { 0, 0.5, 0.15 },
				follow = { 0, -0.5, -0.15 },
			},
		},
	},
	drives = { "Body", "Head", "FrontL", "FrontLowerL", "FrontPawL", "FrontR", "FrontLowerR", "FrontPawR", "HindL", "HindLowerL", "HindPawL", "HindR", "HindLowerR", "HindPawR", "TailBase", "TailArc", "TailTip" },
	rig = "WhiteoutRig",
}
